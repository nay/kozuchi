require File.expand_path(File.dirname(__FILE__) + '/../spec_helper')
require File.expand_path(File.dirname(__FILE__) + '/../controller_spec_helper')
require 'webauthn/fake_client'

describe SessionsController, type: :controller do
  fixtures :users, :preferences

  describe "new" do
    before { get :new, format: :json }

    it "端末に保存されたパスキーから選ばせる値を返し、チャレンジを session に残す" do
      options = JSON.parse(response.body)
      expect(options['challenge']).to eq session[:passkey_request_challenge]
      expect(options['allowCredentials']).to be_empty
      expect(options['userVerification']).to eq 'required'
    end
  end

  describe "create" do
    context "パスキーでログインするとき" do
      let(:client) { WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first) }
      # new で端末に渡し、session に残した値
      let(:challenge) { WebAuthn::Credential.options_for_get.challenge }
      # 端末（client）に作らせて、taroさんが登録したパスキー
      let!(:passkey) do
        created = WebAuthn::Credential.from_create(client.create(user_verified: true))
        users(:taro).passkeys.create!(name: 'iPhone', external_id: created.id, public_key: created.public_key, sign_count: 0)
      end

      before { session[:passkey_request_challenge] = challenge }

      # remember_me は「ログイン状態を記憶」のチェック。チェックしていなければ送られない
      def post_create(remember_me: nil)
        post :create, params: {credential: credential.to_json, remember_me: remember_me}
      end

      context "new で渡した値に、端末で本人確認（指紋認証など）をして署名した結果が送られてきたとき" do
        let(:credential) { client.get(challenge: challenge, user_verified: true) }

        context "初めて送られてきたとき" do
          context "「ログイン状態を記憶」にチェックしていなかったとき" do
            before { post_create }
            it "パスキーの持ち主のtaroさんでログインし、最終使用日時が記録され、ログイン状態は記憶しない" do
              expect(response).to redirect_to(home_path)
              expect(session[:user_id]).to eq users(:taro).id
              expect(passkey.reload.last_used_at).to be_present
              expect(cookies[:auth_token]).to be_nil
            end
          end

          context "「ログイン状態を記憶」にチェックしていたとき" do
            before { post_create(remember_me: '1') }
            it "パスキーの持ち主のtaroさんでログインし、ログイン状態を記憶する" do
              expect(session[:user_id]).to eq users(:taro).id
              expect(cookies[:auth_token]).to eq users(:taro).reload.remember_token
            end
          end
        end

        context "ログインに使われたあと、もう一度送られてきたとき" do
          # 使った回数を数えない端末（同期するパスキーなど）は 0 を返し続けるので、回数の照合では送り直しを防げない
          let(:credential) { client.get(challenge: challenge, user_verified: true, sign_count: 0) }
          before do
            post_create
            expect(session[:user_id]).to eq users(:taro).id # 1回目でログインできていないと、2回目が断られることを確かめられない
            post_create
          end

          it "ログインに失敗し、ログアウトされる" do
            expect(response).to redirect_to(root_path)
            expect(flash[:alert]).to eq 'ログインに失敗しました。'
            expect(session[:user_id]).to be_nil
          end
        end
      end

      context "小槌で削除されたパスキーで署名した結果が送られてきたとき" do
        let(:credential) { client.get(challenge: challenge, user_verified: true) }
        before do
          passkey.destroy
          post_create
        end

        it "ログインに失敗し、端末から消させるために、そのパスキーの ID を次の画面に渡す" do
          expect(response).to redirect_to(root_path)
          expect(flash[:alert]).to eq 'ログインに失敗しました。'
          expect(flash[:unknown_passkey_id]).to eq passkey.external_id
          expect(session[:user_id]).to be_nil
        end
      end

      context "登録されているパスキーで、new で渡したものと違う値に署名した結果が送られてきたとき" do
        let(:credential) { client.get(user_verified: true) }
        before { post_create }

        it "ログインに失敗し、端末から消させるためのパスキーの ID は次の画面に渡さない" do
          expect(response).to redirect_to(root_path)
          expect(flash[:alert]).to eq 'ログインに失敗しました。'
          expect(flash[:unknown_passkey_id]).to be_nil
          expect(session[:user_id]).to be_nil
        end
      end

      context "形の崩れた値が送られてきたとき" do
        let(:credential) { {'type' => 'invalid'} }
        before { post_create }

        it "ログインに失敗する" do
          expect(response).to redirect_to(root_path)
          expect(flash[:alert]).to eq 'ログインに失敗しました。'
          expect(session[:user_id]).to be_nil
        end
      end
    end

    context "パスワードでログインするとき" do
      context "homeさんからtaroさんにシングルログインで切り替えているとき" do
        before do
          login_as :taro
          switched_from :home
        end

        context "どちらのアカウントもあるとき" do
          context "taroさんでログインし直したとき" do
            before { post :create, params: {login: 'taro', password: 'taro'} }

            it "taroさんのまま、切り替えは終わる" do
              expect(response).to redirect_to(home_path)
              expect(session[:user_id]).to eq users(:taro).id
              expect(session[:original_user_id]).to be_nil
            end
          end

          context "ログインに失敗したとき" do
            before { post :create, params: {login: 'taro', password: 'wrong'} }

            it "ログアウトされ、切り替えも終わる" do
              expect(response).to redirect_to(root_path)
              expect(flash[:alert]).to eq 'ログインに失敗しました。'
              expect(session[:user_id]).to be_nil
              expect(session[:original_user_id]).to be_nil
            end
          end
        end

        context "切り替え先のtaroさんのアカウントが削除されているとき" do
          before { users(:taro).destroy }

          context "ほかのユーザーでログインしたとき" do
            before { post :create, params: {login: 'no_mobile_ident_user', password: 'test'} }

            it "そのユーザーになり、切り替えは終わる" do
              expect(response).to redirect_to(home_path)
              expect(session[:user_id]).to eq users(:no_mobile_ident_user).id
              expect(session[:original_user_id]).to be_nil
            end
          end
        end
      end
    end
  end

  describe "destroy" do
    shared_examples_for 'ログアウトされる' do
      it "ログアウトされる" do
        expect(response).to redirect_to(root_path)
        expect(flash[:notice]).to eq 'ログアウトしました。'
        expect(session[:user_id]).to be_nil
        expect(session[:original_user_id]).to be_nil
      end
    end

    context "taroさんが「ログイン状態を記憶」しているとき" do
      before { users(:taro).remember_me }

      context "taroさんでログインしていて、シングルログインで切り替えていないとき" do
        before do
          login_as :taro
          delete :destroy
        end

        it_behaves_like 'ログアウトされる'
        it "taroさんの記憶が消える" do
          expect(users(:taro).reload.remember_token).to be_nil
        end
      end

      context "「ログイン状態を記憶」してログインしたhomeさんから、taroさんにシングルログインで切り替えているとき" do
        before do
          users(:home).remember_me
          login_as :taro
          switched_from :home
        end

        context "どちらのアカウントもあるとき" do
          before { delete :destroy }

          it_behaves_like 'ログアウトされる'
          it "切り替え元のhomeさんの記憶だけが消える" do
            expect(users(:home).reload.remember_token).to be_nil
            expect(users(:taro).reload.remember_token).not_to be_nil
          end
        end

        context "切り替え元のhomeさんのアカウントが削除されているとき" do
          before do
            users(:home).destroy
            delete :destroy
          end

          it_behaves_like 'ログアウトされる'
          it "切り替え先のtaroさんの記憶は消えない" do
            expect(users(:taro).reload.remember_token).not_to be_nil
          end
        end

        context "切り替え先のtaroさんのアカウントが削除されているとき" do
          before do
            users(:taro).destroy
            delete :destroy
          end

          it_behaves_like 'ログアウトされる'
          it "切り替え元のhomeさんの記憶が消える" do
            expect(users(:home).reload.remember_token).to be_nil
          end
        end
      end
    end
  end

  describe "update" do
    context "taroさんでログインしていて、シングルログインで切り替えていないとき" do
      before { login_as :taro }

      context "hanakoさんへのシングルログイン設定がなく、hanakoさんを指定したとき" do
        before { put :update, params: {login: 'hanako'} }

        it "設定が無効なことを伝え、切り替わらない" do
          expect(response).to redirect_to(home_path)
          expect(flash[:alert]).to eq 'hanakoさんへのシングルログイン設定は無効です。ログインID、パスワードが正しいか確認してください。'
          expect(session[:user_id]).to eq users(:taro).id
        end
      end

      context "taroさんにhanakoさんへのシングルログイン設定があり、hanakoさんを指定したとき" do
        before do
          @current_user.single_logins.create!(login: 'hanako', password: 'hanako')
          put :update, params: {login: 'hanako'}
        end

        it "hanakoさんに切り替わる" do
          expect(response).to redirect_to(home_path)
          expect(session[:user_id]).to eq users(:hanako).id
          expect(session[:original_user_id]).to eq users(:taro).id
        end
      end
    end

    context "homeさんからtaroさんにシングルログインで切り替えているとき" do
      before do
        login_as :taro
        switched_from :home
      end

      context "元のhomeさんを指定したとき" do
        before { put :update, params: {login: 'home'} }

        it "homeさんに戻る" do
          expect(response).to redirect_to(home_path)
          expect(session[:user_id]).to eq users(:home).id
          expect(session[:original_user_id]).to be_nil
        end
      end

      context "今のtaroさんを指定したとき" do
        before { put :update, params: {login: 'taro'} }

        it "taroさんのまま変わらない" do
          expect(response).to redirect_to(home_path)
          expect(flash[:notice]).to eq 'taroさんの家計簿に移動しました。'
          expect(flash[:alert]).to be_nil
          expect(session[:user_id]).to eq users(:taro).id
          expect(session[:original_user_id]).to eq users(:home).id
        end
      end

      context "taroさんにhanakoさんへのシングルログイン設定があり、hanakoさんを指定したとき" do
        before do
          @current_user.single_logins.create!(login: 'hanako', password: 'hanako')
          put :update, params: {login: 'hanako'}
        end

        it "操作できずにホームに戻され、切り替わらない" do
          expect(response).to redirect_to(home_path)
          expect(flash[:alert]).to include('切り替えているあいだは操作できません')
          expect(session[:user_id]).to eq users(:taro).id
          expect(session[:original_user_id]).to eq users(:home).id
        end
      end
    end
  end
end
