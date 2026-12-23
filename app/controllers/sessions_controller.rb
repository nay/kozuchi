# This controller handles the login/logout function of the site.
class SessionsController < ApplicationController
  skip_before_action :login_required, :only => [:new, :create, :destroy]
  skip_before_action :log_out_if_switching_user_missing, only: [:create, :destroy] # ログインもログアウトも、切り替えの状態にかかわらず切り替えを終わらせる
  before_action :reject_while_switched, only: :update, unless: :switching_to_original_or_current_user? # 切り替え中は、切り替え先のユーザーのシングルログイン設定を使えない
  
  # パスキーでログインするときに端末に渡す値を JSON で返す
  def new
    options = WebAuthn::Credential.options_for_get(user_verification: "required") # 端末に保存されたパスキーから選ばせるので、使えるパスキーは指定しない
    session[:passkey_request_challenge] = options.challenge
    render json: options
  end

  def create
    if params[:passport] != "1" # utnをつかった簡単ログインでなければ
      self.original_user = nil # ログインし直したら、シングルログインの切り替えを終わらせる
      self.current_user = params[:credential].present? ? authenticate_with_passkey : User.authenticate(params[:login], params[:password])
    end
    if logged_in? # utnを使った簡単ログインの場合、上記をスキップしてここで自動ログインされる
      if params[:remember_me] == "1"
        current_user.remember_me unless current_user.remember_token?
        cookies[:auth_token] = { :value => self.current_user.remember_token , :expires => self.current_user.remember_token_expires_at }
      end
      flash[:signal_accepted_passkeys] = true # ほかの端末で削除したパスキーなどがこの端末に残っていたら、次に出す画面で消させる
      redirect_back_or_default(url_for(:controller => 'home', :action => 'index'))
    else
      flash[:alert] = "ログインに失敗しました。"
      flash[:login] = params[:login]
      redirect_to root_path
    end
  end

  # シングルログインによるログインユーザー変更
  # ログインしているときだけ使う
  # login だけが指定され、中でSingeLoginデータを参照して認証を行う。
  # 認証された場合、current_user を入れ替える。
  # original_current_user が未設定の場合、変更前に current_user を入れる。
  def update
    raise InvalidParameterError unless params[:login]
    if original_user && original_user.login == params[:login]
      self.current_user = original_user
      self.original_user = nil
    elsif current_user.login == params[:login] # 古いページなどから実行して切り替え済みの場合、エラーにしない。表示を変える意味もあまりないので成功扱い。
      flash[:notice] = "#{current_user.login}さんの家計簿に移動しました。"
      redirect_to_target_feature
      return
    else
      single_login = current_user.single_logins.find_by(login: params[:login])
      if !single_login || !single_login.active?
        flash[:alert] = "#{params[:login]}さんへのシングルログイン設定は無効です。ログインID、パスワードが正しいか確認してください。"
        redirect_to_target_feature
        return
      end
      self.original_user = self.current_user
      self.current_user = User.find_by(login: single_login.login)
    end

    # ユーザー依存の情報（勘定や記入のidに関するものなど）をクリアする。年や月など有用な情報は保持する。
    clear_user_session
    # 一覧の登録フォームに書きかけていた摘要と金額を、切り替え先の一覧の登録フォームに1回だけ渡す。口座は切り替え先にないので渡さない
    flash[:deal_draft] = deal_draft_params.to_h if params[:deal_draft]
    flash[:notice] = "#{current_user.login}さんの家計簿に移動しました。"
    redirect_to_target_feature
  end

  def destroy
    (session[:original_user_id] ? original_user : current_user)&.forget_me # このブラウザでログインした人（切り替え中なら切り替え元）の「ログイン状態を記憶」を消す
    cookies.delete :auth_token
    reset_session
    flash[:notice] = "ログアウトしました。"
    redirect_back_or_default(root_path)
  end

  private

  def authenticate_with_passkey
    challenge = session.delete(:passkey_request_challenge) # 確かめる途中で例外が出ても、同じチャレンジを続けて使えないよう、先に消す（同時に届いたリクエストどうしは、どちらも消す前の session を読むので防げない）
    credential = JSON.parse(params[:credential])
    passkey = Passkey.authenticate(credential, challenge)
    flash[:unknown_passkey_id] = credential["id"] unless passkey # 削除したパスキーなどが端末に残っているので、次に出す画面で消させる
    passkey&.user
  rescue StandardError => e
    logger.warn "パスキーでログインできませんでした: #{e.class}: #{e.message}" # ROOT_URL の設定の誤り（WebAuthn::OriginVerificationError）などに気づけるようにする
    nil
  end

  def deal_draft_params
    entry_attributes = [:summary, :amount, :reversed_amount, :line_number]
    params.require(:deal_draft).permit(:summary, :summary_mode, debtor_entries_attributes: entry_attributes, creditor_entries_attributes: entry_attributes)
  end

  def switching_to_original_or_current_user?
    [original_user&.login, current_user.login].include?(params[:login])
  end

  def redirect_to_target_feature
    redirect_to case params[:to]
                when 'deals'
                  deals_path
                else
                  home_path
                end
  end

end
