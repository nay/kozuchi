require File.expand_path(File.dirname(__FILE__) + '/../../spec_helper')
require File.expand_path(File.dirname(__FILE__) + '/../../controller_spec_helper')
require 'webauthn/fake_client'

describe Settings::PasskeysController, type: :controller do
  fixtures :users

  before do
    login_as :taro
  end

  # 端末にパスキーを作らせるときに使う値を、new で受け取る
  def creation_options
    get :new, format: :json
    JSON.parse(response.body)
  end

  response_should_be_redirected_without_login { get :index }

  describe "index" do
    context "シングルログインで切り替えていないとき" do
      it "成功し、「戻る」などで古い一覧が出て端末に知らされないよう、ブラウザに保存させない" do
        get :index
        expect(response).to be_successful
        expect(response.headers['Cache-Control']).to include('no-store')
      end

      context "登録中のパスキーが2つあるとき" do
        render_views
        fixtures :preferences

        before do
          @current_user.ensure_webauthn_user_handle
          @current_user.passkeys.create!(name: 'iPhone', external_id: 'iphone-id', public_key: 'public-key')
          @current_user.passkeys.create!(name: 'iPad', external_id: 'ipad-id', public_key: 'public-key')
          get :index
        end

        it "2つとも、端末に知らせる一覧に入る" do
          options = JSON.parse(Capybara.string(response.body).find('[data-controller="passkey-signal"]')['data-passkey-signal-options-value'])
          expect(options['allAcceptedCredentialIds']).to match_array ['iphone-id', 'ipad-id']
        end
      end
    end

    context "homeさんからシングルログインで切り替えているとき" do
      before do
        switched_from :home
        get :index
      end
      it_behaves_like '切り替え中なので操作できず、ホームに戻される'
    end
  end

  describe "new" do
    context "シングルログインで切り替えていないとき" do
      it "ログインIDと、ログインIDとは別のユーザーハンドルを、パスキーの持ち主として返す" do
        options = creation_options
        expect(options['user']['name']).to eq 'taro'
        expect(options['user']['id']).to eq @current_user.reload.webauthn_user_handle
        expect(options['user']['id']).not_to eq 'taro'
      end

      it "2回目以降も、同じユーザーハンドルを返す" do
        first = creation_options['user']['id']
        expect(creation_options['user']['id']).to eq first
      end

      context "登録済みのパスキーがあるとき" do
        before { @current_user.passkeys.create!(name: 'iPhone', external_id: 'registered-id', public_key: 'public-key') }
        it "登録済みのパスキーを、作らないものとして返す" do
          expect(creation_options['excludeCredentials'].map { |c| c['id'] }).to eq ['registered-id']
        end
      end
    end

    context "homeさんからシングルログインで切り替えているとき" do
      before do
        switched_from :home
        get :new, format: :json
      end
      it_behaves_like '切り替え中なので操作できず、ホームに戻される'
    end
  end

  describe "create" do
    let(:client) { WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first) }
    # new で端末に渡し、session に残した値
    let(:challenge) { WebAuthn::Credential.options_for_create(user: {id: 'user-handle', name: 'taro'}).challenge }
    let(:name) { 'iPhone' }

    before { session[:passkey_creation_challenge] = challenge }

    def post_create
      post :create, params: {passkey: {name: name}, credential: credential.to_json}
    end

    shared_examples_for '登録されず、一覧に戻される' do
      it "登録されず、一覧に戻される" do
        expect(response).to redirect_to(settings_passkeys_path)
        expect(flash[:alert]).to eq 'パスキーを登録できませんでした。お手数ですが、もう一度登録してください。'
        expect(@current_user.passkeys.map(&:name)).not_to include(name)
      end
    end

    context "シングルログインで切り替えていないとき" do
      context "new で渡した値で、端末で本人確認（指紋認証など）をして作られたパスキーのとき" do
        let(:credential) { client.create(challenge: challenge, user_verified: true) }

        context "名前があるとき" do
          before { post_create }
          it "登録され、一覧に戻される" do
            expect(response).to redirect_to(settings_passkeys_path)
            expect(flash[:notice]).to eq 'パスキー「iPhone」を登録しました。'
            expect(@current_user.passkeys.map { |p| [p.name, p.external_id] }).to eq [['iPhone', credential['id']]]
          end
        end

        context "名前がないとき" do
          let(:name) { '' }
          before { post_create }
          it "登録されず、名前のエラーが出る。「戻る」などで古い一覧が端末に知らされないよう、ブラウザに保存されない" do
            expect(response).to be_successful
            expect(response.headers['Cache-Control']).to include('no-store')
            expect(assigns(:passkey).errors).to be_of_kind(:name, :blank)
            expect(@current_user.passkeys).to be_empty
          end
        end
      end

      context "new で渡したものと違う値で作られたパスキーのとき" do
        let(:credential) { client.create(user_verified: true) }
        before { post_create }
        it_behaves_like '登録されず、一覧に戻される'
      end

      context "端末で本人確認をせずに作られたパスキーのとき" do
        let(:credential) { client.create(challenge: challenge, user_verified: false) }
        before { post_create }
        it_behaves_like '登録されず、一覧に戻される'
      end

      context "形の崩れた値が送られてきたとき" do
        let(:credential) { {'type' => 'invalid'} }
        before { post_create }
        it_behaves_like '登録されず、一覧に戻される'
      end

      context "登録済みのパスキーと同じ ID のパスキーが送られてきたとき" do
        let(:credential) { client.create(challenge: challenge, user_verified: true) }
        before do
          users(:hanako).passkeys.create!(name: 'iPad', external_id: credential['id'], public_key: 'public-key')
          post_create
        end
        it_behaves_like '登録されず、一覧に戻される'
      end

      context "パスキーが送られてこなかったとき（ブラウザで JS が動かなかったなど）" do
        before { post :create, params: {passkey: {name: name}} }
        it_behaves_like '登録されず、一覧に戻される'
      end

      context "new で渡した値で、すでに別のパスキーを登録したとき" do
        let(:credential) { client.create(challenge: challenge, user_verified: true) }
        before do
          post :create, params: {passkey: {name: 'iPad'}, credential: client.create(challenge: challenge, user_verified: true).to_json}
          post_create
        end
        it_behaves_like '登録されず、一覧に戻される'
      end
    end

    context "homeさんからシングルログインで切り替えているとき" do
      let(:credential) { client.create(challenge: challenge, user_verified: true) }
      before do
        switched_from :home
        post_create
      end
      it_behaves_like '切り替え中なので操作できず、ホームに戻される'
      it "登録されない" do
        expect(Passkey.count).to eq 0
      end
    end
  end

  describe "destroy" do
    let(:passkey) { @current_user.passkeys.create!(name: 'iPhone', external_id: 'taro-id', public_key: 'public-key') }

    context "シングルログインで切り替えていないとき" do
      context "自分のパスキーのとき" do
        before { delete :destroy, params: {id: passkey.id} }
        it "削除され、一覧に戻される" do
          expect(response).to redirect_to(settings_passkeys_path)
          expect(flash[:notice]).to eq 'パスキー「iPhone」を削除しました。'
          expect(Passkey.exists?(passkey.id)).to be false
        end
      end

      context "ほかの人のパスキーのとき" do
        let!(:others) { users(:hanako).passkeys.create!(name: 'iPad', external_id: 'hanako-id', public_key: 'public-key') }
        it "見つからないものとして扱われ、削除されない" do
          expect { delete :destroy, params: {id: others.id} }.to raise_error(ActiveRecord::RecordNotFound)
          expect(Passkey.exists?(others.id)).to be true
        end
      end
    end

    context "homeさんからシングルログインで切り替えているとき" do
      before do
        switched_from :home
        delete :destroy, params: {id: passkey.id}
      end
      it_behaves_like '切り替え中なので操作できず、ホームに戻される'
      it "削除されない" do
        expect(Passkey.exists?(passkey.id)).to be true
      end
    end
  end
end
