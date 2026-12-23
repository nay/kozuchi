class Settings::PasskeysController < ApplicationController
  menu_group "設定"
  menu Passkey.model_name.human

  before_action :reject_while_switched # パスキーは自分の本来のアカウントに対してしか設定できない（切り替え先のアカウントに設定できると、アカウントの持ち主がログインの許可のコントロール権を持つという原則が崩れるため）
  before_action :find_passkey, only: :destroy

  # JSON では、登録中のパスキーの一覧を、端末に渡す形（Signal API の signalAllAcceptedCredentials の引数）で返す
  def index
    respond_to do |format|
      format.html { @passkey = Passkey.new }
      format.json { render json: {rpId: WebAuthn.configuration.rp_id, userId: current_user.webauthn_user_handle, allAcceptedCredentialIds: current_user.passkeys.pluck(:external_id)} }
    end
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
    flash[:signal_accepted_passkeys] = true # 次に出す画面で、削除したパスキーを端末からも消させる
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
