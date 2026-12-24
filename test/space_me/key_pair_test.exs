defmodule SpaceMe.KeyPairTest do
  use ExUnit.Case, async: true

  alias SpaceMe.KeyPair

  test "signs and verifies data and rejects tampering" do
    keys = KeyPair.generate()
    signature = KeyPair.sign("space-me", keys.private_key_pem)

    assert KeyPair.verify("space-me", signature, keys.public_key_pem)
    refute KeyPair.verify("tampered", signature, keys.public_key_pem)
  end
end
