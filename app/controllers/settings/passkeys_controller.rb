class Settings::PasskeysController < ApplicationController
  menu_group "設定"
  menu Passkey.model_name.human

  before_action :reject_while_switched # パスキーは、相手がパスワードを変えた後もログインできてしまうため
  before_action :find_passkey, only: :destroy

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
    begin
      credential = WebAuthn::Credential.from_create(JSON.parse(params.require(:credential)))
      credential.verify(session.delete(:passkey_creation_challenge), user_verification: true)
    rescue StandardError => e # 形の崩れた値には、WebAuthn::Error のほかにも、さまざまな例外が出るため
      logger.warn "パスキーを登録できませんでした: #{e.class}: #{e.message}" # ROOT_URL の設定の誤り（WebAuthn::OriginVerificationError）などに気づけるようにする
      flash[:alert] = "パスキーを登録できませんでした。お手数ですが、もう一度登録してください。"
      redirect_to settings_passkeys_path
      return
    end
    @passkey = Passkey.new(passkey_params.merge(user: current_user, external_id: credential.id, public_key: credential.public_key, sign_count: credential.sign_count))
    if @passkey.save
      flash[:notice] = "#{Passkey.model_name.human}「#{@passkey.name}」を登録しました。"
      redirect_to settings_passkeys_path
    else
      render :index
    end
  end

  def destroy
    @passkey.destroy
    flash[:notice] = "#{Passkey.model_name.human}「#{@passkey.name}」を削除しました。"
    redirect_to settings_passkeys_path
  end

  private

  def passkey_params
    params.require(:passkey).permit(:name)
  end

  def find_passkey
    @passkey = current_user.passkeys.find(params[:id])
  end
end
