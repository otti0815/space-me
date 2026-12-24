defmodule SpaceMe.KeyPair do
  def generate do
    private_key = :public_key.generate_key({:rsa, 2048, 65_537})
    public_key = {:RSAPublicKey, elem(private_key, 2), elem(private_key, 3)}

    %{
      private_key_pem: encode(:RSAPrivateKey, private_key),
      public_key_pem: encode(:RSAPublicKey, public_key)
    }
  end

  def sign(data, pem) do
    pem
    |> decode()
    |> then(&:public_key.sign(data, :sha256, &1))
  end

  def verify(data, signature, pem) do
    key = decode(pem)
    :public_key.verify(data, :sha256, signature, key)
  rescue
    _ -> false
  end

  def decode(pem) do
    [entry] = :public_key.pem_decode(pem)
    :public_key.pem_entry_decode(entry)
  end

  defp encode(type, key) do
    :public_key.pem_encode([:public_key.pem_entry_encode(type, key)])
  end
end
