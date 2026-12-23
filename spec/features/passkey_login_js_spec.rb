require 'spec_helper'

describe "パスキーでのログイン", type: :feature, js: true do
  fixtures :users, :accounts, :preferences

  include_context "パスキーを使えるブラウザ"
  include_context "太郎 logged in"

  # taroさんが画面からパスキーを登録し、仮想の認証器（端末）と小槌の両方にパスキーがある状態にする
  before do
    visit settings_passkeys_path
    @authenticator_id = add_virtual_authenticator
    fill_in 'passkey_name', with: 'iPhone'
    click_button '新しいパスキーを登録'
    expect(flash_notice).to have_content('パスキー「iPhone」を登録しました。') # 登録が済むのを待つ
  end

  # ログアウトして、ログイン画面に戻る
  def log_out
    click_button 'taroさんでログイン中'
    click_link 'ログアウト'
  end

  # 仮想の認証器は、自動入力の要求にも、選ぶ操作を待たずにすぐ応える。そのため、ログイン画面に戻れば候補から選んだのと同じことになり、選ばずにいる状態は端末からパスキーを消して作る
  context "ログインID 欄の自動入力の候補にパスキーを出せるブラウザのとき" do
    context "利用者が自動入力の候補からパスキーを選んだとき" do
      before { log_out }

      it "taroさんでログインし、パスキーの最終使用日時が記録される" do
        expect(page).to have_button('taroさんでログイン中')
        expect(page).to have_current_path(home_path)
        expect(users(:taro).passkeys.first.last_used_at).to be_present
      end
    end

    context "利用者が自動入力の候補からパスキーを選ばずにいるとき" do
      before { page.driver.browser.page.command("WebAuthn.clearCredentials", authenticatorId: @authenticator_id) }

      context "ログイン画面を開き、自動入力に使うチャレンジを受け取っている途中のとき" do
        let(:release_challenge) { Queue.new }

        # チャレンジの受け取りはすぐ終わるので、release_challenge に入れるまで、ブラウザに受け取らせずに止めておく
        before do
          page.driver.browser.network.intercept(pattern: "*/login/new.json*")
          page.driver.browser.on(:request) do |request|
            release_challenge.pop(timeout: 10)
            request.continue
          end
          log_out
        end
        after { release_challenge << true } # 途中で失敗しても、止めたままにしない

        it "受け取り終わるまで「パスキーでログイン」を押せず、受け取り終わると押せるようになる" do
          expect(page).to have_button('パスキーでログイン', disabled: true)
          release_challenge << true
          expect(page).to have_button('パスキーでログイン', disabled: false)
        end
      end
    end
  end

  context "ログインID 欄の自動入力の候補にパスキーを出せないブラウザのとき" do
    before do
      page.driver.browser.page.command("Page.addScriptToEvaluateOnNewDocument", source: "PublicKeyCredential.isConditionalMediationAvailable = async () => false")
      log_out
      expect(flash_notice).to have_content('ログアウトしました。')
    end

    context "小槌に登録されているパスキーのとき" do
      context "「ログイン状態を記憶」にチェックせずに「パスキーでログイン」を押したとき" do
        before { click_button 'パスキーでログイン' }

        it "taroさんでログインし、ログイン状態は記憶しない" do
          expect(page).to have_button('taroさんでログイン中')
          expect(page).to have_current_path(home_path)
          expect(page.driver.browser.cookies['auth_token']).to be_nil
        end
      end

      context "「ログイン状態を記憶」にチェックして「パスキーでログイン」を押したとき" do
        before do
          check 'remember_me'
          click_button 'パスキーでログイン'
        end

        it "taroさんでログインし、ログイン状態を記憶する" do
          expect(page).to have_button('taroさんでログイン中')
          expect(page.driver.browser.cookies['auth_token'].value).to eq users(:taro).reload.remember_token
        end
      end
    end

    context "小槌で削除されたパスキーのとき" do
      before { users(:taro).passkeys.destroy_all }

      context "「パスキーでログイン」を押したとき" do
        before { click_button 'パスキーでログイン' }

        it "ログインに失敗し、端末からもそのパスキーが消える" do
          expect(page).to have_css('.alert-danger', text: 'ログインに失敗しました。')
          expect(page).to have_current_path(root_path)
          expect_no_credentials_on_authenticator
        end
      end
    end

    context "端末に残っているパスキーが小槌で削除されていて、パスワードでログインしたとき" do
      before do
        users(:taro).passkeys.destroy_all
        fill_in 'login', with: 'taro'
        fill_in 'password', with: 'taro'
        click_button 'ログイン'
      end

      it "ログインし、端末からもそのパスキーが消える" do
        expect(page).to have_button('taroさんでログイン中')
        expect_no_credentials_on_authenticator
      end
    end

    context "端末に残っているパスキーが小槌に登録されていて、パスワードでログインしたとき" do
      before do
        page.driver.browser.page.command("Page.addScriptToEvaluateOnNewDocument", source: "const signal = PublicKeyCredential.signalAllAcceptedCredentials.bind(PublicKeyCredential); PublicKeyCredential.signalAllAcceptedCredentials = async options => { await signal(options); document.title = '渡し終えた' }") # 端末に一覧を渡し終えたことを、タイトルで見られるようにする
        fill_in 'login', with: 'taro'
        fill_in 'password', with: 'taro'
        click_button 'ログイン'
      end

      it "ログインし、端末のパスキーは消えない" do
        expect(page).to have_title('渡し終えた')
        expect(page).to have_button('taroさんでログイン中')
        expect(credentials_count_on_authenticator).to eq 1
      end
    end
  end
end
