require File.expand_path(File.dirname(__FILE__) + '/../spec_helper')
require 'webauthn/fake_client'

describe Passkey do
  fixtures :users

  describe ".authenticate" do
    let(:client) { WebAuthn::FakeClient.new(WebAuthn.configuration.allowed_origins.first) }
    # ログインのときに端末に渡した値
    let(:challenge) { WebAuthn::Credential.options_for_get.challenge }
    # 端末（client）に作らせて、taroさんが登録したパスキー
    let!(:passkey) do
      created = WebAuthn::Credential.from_create(client.create(user_verified: true))
      users(:taro).passkeys.create!(name: 'iPhone', external_id: created.id, public_key: created.public_key, sign_count: created.sign_count)
    end

    context "渡した値で、端末で本人確認（指紋認証など）をして返されたとき" do
      let(:credential) { client.get(challenge: challenge, user_verified: true) }

      it "使われたパスキーを返し、署名の回数と最終使用日時を記録する" do
        expect(Passkey.authenticate(credential, challenge)).to eq passkey
        passkey.reload
        expect(passkey.sign_count).to eq WebAuthn::Credential.from_get(credential).sign_count
        expect(passkey.last_used_at).to be_present
      end
    end

    context "登録されていないパスキーで返されたとき" do
      let(:credential) { client.get(challenge: challenge, user_verified: true) }
      before { passkey.destroy }

      it "nil を返す" do
        expect(Passkey.authenticate(credential, challenge)).to be_nil
      end
    end

    context "渡したものと違う値で返されたとき" do
      let(:credential) { client.get(user_verified: true) }

      it "例外を出し、最終使用日時を記録しない" do
        expect { Passkey.authenticate(credential, challenge) }.to raise_error(WebAuthn::ChallengeVerificationError)
        expect(passkey.reload.last_used_at).to be_nil
      end
    end

    context "端末で本人確認をせずに返されたとき" do
      let(:credential) { client.get(challenge: challenge, user_verified: false) }

      it "例外を出し、最終使用日時を記録しない" do
        expect { Passkey.authenticate(credential, challenge) }.to raise_error(WebAuthn::UserVerifiedVerificationError)
        expect(passkey.reload.last_used_at).to be_nil
      end
    end

    context "署名の回数が、記録より進んでいないとき（パスキーが複製された疑いがある）" do
      let(:credential) { client.get(challenge: challenge, user_verified: true, sign_count: passkey.sign_count) }
      before { passkey.update!(sign_count: 10) }

      it "例外を出し、最終使用日時を記録しない" do
        expect { Passkey.authenticate(credential, challenge) }.to raise_error(WebAuthn::SignCountVerificationError)
        expect(passkey.reload.last_used_at).to be_nil
      end
    end
  end
end
