defmodule SpaceMe.Accounts.Service do
  alias SpaceMe.Accounts.{Invite, Setting, User}
  alias SpaceMe.Federation.Actor
  alias SpaceMe.{KeyPair, Repo, URLs}

  def register(params) do
    email = params |> Map.get("email", "") |> String.trim() |> String.downcase()
    username = params |> Map.get("username", "") |> String.trim() |> String.downcase()
    password = Map.get(params, "password", "")
    confirmation = Map.get(params, "password_confirmation", "")

    with :ok <- validate_password(password, confirmation),
         {:ok, keys} <- {:ok, KeyPair.generate()},
         {:ok, result} <- create_account(email, username, password, params, keys) do
      {:ok, result}
    end
  end

  def authenticate(email, password) do
    email = email |> String.trim() |> String.downcase()

    case User |> Ash.Query.for_read(:by_email, %{email: email}) |> Ash.read_one() do
      {:ok, %User{} = user} ->
        if Bcrypt.verify_pass(password, user.hashed_password) do
          {:ok, user}
        else
          {:error, :invalid_credentials}
        end

      {:ok, nil} ->
        Bcrypt.no_user_verify()
        {:error, :invalid_credentials}

      {:error, error} ->
        {:error, error}
    end
  end

  def get_user(id) do
    case Ash.get(User, id, load: [:actor]) do
      {:ok, user} -> {:ok, user}
      {:error, error} -> {:error, error}
    end
  end

  def registration_mode do
    case Setting |> Ash.Query.for_read(:by_key, %{key: "registration_mode"}) |> Ash.read_one() do
      {:ok, %Setting{value: value}} when value in ["open", "invite", "closed"] ->
        String.to_atom(value)

      _ ->
        :open
    end
  end

  def set_registration_mode(mode) when mode in ["open", "invite", "closed"] do
    case Setting |> Ash.Query.for_read(:by_key, %{key: "registration_mode"}) |> Ash.read_one() do
      {:ok, %Setting{} = setting} -> Ash.update(setting, %{value: mode}, action: :update)
      {:ok, nil} -> Ash.create(Setting, %{key: "registration_mode", value: mode}, action: :create)
      {:error, error} -> {:error, error}
    end
  end

  def set_registration_mode(_), do: {:error, "Invalid registration mode."}

  def create_invite(admin, expires_in_days \\ 7) do
    expires_at =
      DateTime.utc_now()
      |> DateTime.add(max(1, min(expires_in_days, 365)) * 86_400, :second)
      |> DateTime.truncate(:second)

    Invite
    |> Ash.create(
      %{
        code: Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false),
        created_by_id: admin.id,
        expires_at: expires_at
      },
      action: :create
    )
  end

  def list_invites do
    Invite
    |> Ash.Query.for_read(:read)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(50)
    |> Ash.read!()
  end

  defp create_account(email, username, password, params, keys) do
    Repo.transaction(fn ->
      first_user? = Ash.count!(User) == 0

      with :ok <- ensure_registration_allowed(first_user?, params),
           {:ok, user} <- create_user(email, username, password, first_user?),
           {:ok, actor} <- create_actor(user, keys),
           :ok <- redeem_invite(first_user?, params, user) do
        %{user: user, actor: actor}
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp create_user(email, username, password, first_user?) do
    role = if first_user?, do: :admin, else: :user

    User
    |> Ash.create(
      %{
        email: email,
        username: username,
        hashed_password: Bcrypt.hash_pwd_salt(password),
        role: role
      },
      action: :register
    )
  end

  defp create_actor(user, keys) do
    Actor
    |> Ash.create(
      Map.merge(keys, %{
        uri: URLs.local_actor_url(user.username),
        username: user.username,
        domain: URLs.local_domain(),
        display_name: user.username,
        bio: "",
        profile_song_title: "",
        accent_color: "#ff4fd8",
        background_color: "#10152f",
        text_color: "#f7f5ff",
        font_family: :system,
        layout: :cosmic,
        is_local: true,
        user_id: user.id
      }),
      action: :create
    )
  end

  defp ensure_registration_allowed(true, _params), do: :ok

  defp ensure_registration_allowed(false, params) do
    case registration_mode() do
      :closed -> {:error, "Registration is closed."}
      :invite -> ensure_valid_invite(Map.get(params, "invite_code", ""))
      :open -> :ok
    end
  end

  defp ensure_valid_invite(code) do
    case Invite |> Ash.Query.for_read(:by_code, %{code: code}) |> Ash.read_one() do
      {:ok, %Invite{used_at: nil, expires_at: expiry}} ->
        if is_nil(expiry) or DateTime.compare(expiry, DateTime.utc_now()) == :gt do
          :ok
        else
          {:error, "This invite has expired."}
        end

      {:ok, %Invite{}} ->
        {:error, "This invite has already been used."}

      _ ->
        {:error, "A valid invite code is required."}
    end
  end

  defp redeem_invite(true, _params, _user), do: :ok

  defp redeem_invite(false, params, user) do
    if registration_mode() == :invite do
      code = Map.get(params, "invite_code", "")
      {:ok, invite} = Invite |> Ash.Query.for_read(:by_code, %{code: code}) |> Ash.read_one()

      case Ash.update(
             invite,
             %{used_by_id: user.id, used_at: DateTime.utc_now() |> DateTime.truncate(:second)},
             action: :redeem
           ) do
        {:ok, _} -> :ok
        {:error, error} -> {:error, error}
      end
    else
      :ok
    end
  end

  defp validate_password(password, _confirmation) when byte_size(password) < 12,
    do: {:error, "Password must be at least 12 characters."}

  defp validate_password(password, _confirmation) when byte_size(password) > 128,
    do: {:error, "Password must be at most 128 characters."}

  defp validate_password(password, confirmation) when password != confirmation,
    do: {:error, "Password confirmation does not match."}

  defp validate_password(_, _), do: :ok
end
