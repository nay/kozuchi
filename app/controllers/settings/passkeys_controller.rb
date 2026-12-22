class Settings::PasskeysController < ApplicationController
  menu_group "設定"
  menu Passkey.model_name.human

  before_action :reject_while_switched # パスキーは自分の本来のアカウントに対してしか設定できない（切り替え先のアカウントに設定できると、アカウントの持ち主がログインの許可のコントロール権を持つという原則が崩れるため）
  before_action :find_passkey, only: :destroy
  before_action :no_store, only: [:index, :create] # この画面は、登録中のパスキーの一覧を端末に知らせ、一覧に無いものを端末から消させる。「戻る」などで古い画面が出ると、あとから登録したパスキーまで消させてしまうので、ブラウザに保存させないこと

  def index
    @passkey = Passkey.new
  end

  # パスキーを作るときに端末に渡す値を JSON で返す
  def new
    current_user.ensure_webauthn_user_handle
    options = WebAuthn::Credential.options_for_create(
      user: {id: current_user.webauthn_user_handle, name: current_user.login, display_name: current_user.login},
      exclude: current_user.passkeys.map(&:external_id),
      authenticator_selection: {resident_key: "required", user_verification: "required"}
    )
    session[:passkey_creation_challenge] = options.challenge
    render json: options
  end

  def create
    challenge = session.delete(:passkey_creation_challenge) # 確かめる途中で例外が出ても、同じチャレンジを続けて使えないよう、begin の前で消す（同時に届いたリクエストどうしは、どちらも消す前の session を読むので防げない）
    begin
      credential = WebAuthn::Credential.from_create(JSON.parse(params.require(:credential)))
      credential.verify(challenge, user_verification: true)
    rescue StandardError => e # 形の崩れた値には、WebAuthn::Error のほかにも、さまざまな例外が出るため
      reject_registration(e)
      return
    end
    @passkey = Passkey.new(passkey_params.merge(user: current_user, external_id: credential.id, public_key: credential.public_key, sign_count: credential.sign_count))
    if @passkey.save
      flash[:notice] = "#{Passkey.model_name.human}「#{@passkey.name}」を登録しました。"
      redirect_to settings_passkeys_path
    else
      render :index
    end
  rescue ActiveRecord::RecordNotUnique => e # 同じパスキーの登録が同時に届いたときや、細工された値で ID が重なったとき
    reject_registration(e)
  end

  def destroy
    @passkey.destroy
    flash[:notice] = "#{Passkey.model_name.human}「#{@passkey.name}」を削除しました。"
    redirect_to settings_passkeys_path
  end

  private

  def reject_registration(error)
    logger.warn "パスキーを登録できませんでした: #{error.class}: #{error.message}" # ROOT_URL の設定の誤り（WebAuthn::OriginVerificationError）などに気づけるようにする
    flash[:alert] = "#{Passkey.model_name.human}を登録できませんでした。お手数ですが、もう一度登録してください。"
    redirect_to settings_passkeys_path
  end

  def passkey_params
    params.require(:passkey).permit(:name)
  end

  def find_passkey
    @passkey = current_user.passkeys.find(params[:id])
  end
end
