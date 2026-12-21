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
      users(:taro).passkeys.create!(name: 'iPhone', external_id: created.id, public_key: created.public_key, sign_count: 0)
    end

    context "渡した値に、端末で本人確認（指紋認証など）をして署名し、記録より進んだ署名の回数を付けて返されたとき" do
      let(:credential) { client.get(challenge: challenge, user_verified: true, sign_count: 5) }

      it "使われたパスキーを返し、署名の回数と最終使用日時を記録する" do
        expect(Passkey.authenticate(credential, challenge)).to eq passkey
        passkey.reload
        expect(passkey.sign_count).to eq 5
        expect(passkey.last_used_at).to be_present
      end
    end

    context "渡した値に、端末で本人確認をして署名し、記録と同じ 0 の署名の回数を付けて返されたとき（回数を数えない端末）" do
      let(:credential) { client.get(challenge: challenge, user_verified: true, sign_count: 0) }

      it "使われたパスキーを返し、最終使用日時を記録する" do
        expect(Passkey.authenticate(credential, challenge)).to eq passkey
        expect(passkey.reload.last_used_at).to be_present
      end
    end

    context "登録されていないパスキーで返されたとき" do
      let(:credential) { client.get(challenge: challenge, user_verified: true) }
      before { passkey.destroy }

      it "nil を返す" do
        expect(Passkey.authenticate(credential, challenge)).to be_nil
      end
    end

    context "渡したものと違う値に署名して返されたとき" do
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

    context "記録した署名の回数が 1 以上で、それより進んでいない回数を付けて返されたとき（パスキーが複製された疑いがある）" do
      let(:credential) { client.get(challenge: challenge, user_verified: true, sign_count: 10) }
      before { passkey.update!(sign_count: 10) }

      it "例外を出し、最終使用日時を記録しない" do
        expect { Passkey.authenticate(credential, challenge) }.to raise_error(WebAuthn::SignCountVerificationError)
        expect(passkey.reload.last_used_at).to be_nil
      end
    end
  end
end
