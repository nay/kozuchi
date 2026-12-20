require 'spec_helper'

describe "パスキーでのログイン", type: :feature, js: true do
  fixtures :users, :accounts, :preferences

  include_context "パスキーを使えるブラウザ"
  include_context "太郎 logged in"

  # taroさんが画面からパスキーを登録し、仮想の認証器（端末）と小槌の両方にパスキーがある状態にする（端末にパスキーを作るには、登録の手順を通す必要があるので、画面から登録する）
  before do
    visit settings_passkeys_path
    add_virtual_authenticator
    fill_in 'passkey_name', with: 'iPhone'
    click_button '新しいパスキーを登録'
    expect(flash_notice).to have_content('パスキー「iPhone」を登録しました。') # 登録が済むのを待つ
  end

  # ログアウトして、ログイン画面に戻る
  def log_out
    click_button 'taroさんでログイン中'
    click_link 'ログアウト'
  end

  context "ログインID 欄の自動入力の候補にパスキーを出せるブラウザのとき" do
    # 仮想の認証器は、自動入力の要求にも、選ぶ操作を待たずにすぐ応えるので、ログイン画面に戻れば候補から選んだのと同じことになる
    context "ログイン画面で、自動入力の候補からパスキーを選んだとき" do
      before { log_out }

      it "taroさんでログインし、パスキーの最終使用日時が記録される" do
        expect(page).to have_button('taroさんでログイン中')
        expect(page).to have_current_path(home_path)
        expect(users(:taro).passkeys.first.last_used_at).to be_present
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

        it "ログインに失敗する" do
          expect(page).to have_css('.alert-danger', text: 'ログインに失敗しました。')
          expect(page).to have_current_path(root_path)
        end
      end
    end
  end
end
