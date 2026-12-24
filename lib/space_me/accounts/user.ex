defmodule SpaceMe.Accounts.User do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Accounts,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "users"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :register do
      accept [:email, :username, :hashed_password, :role]
      require_attributes [:email, :username, :hashed_password]
    end

    read :by_email do
      argument :email, :string, allow_nil?: false
      filter expr(email == ^arg(:email))
    end

    read :by_username do
      argument :username, :string, allow_nil?: false
      filter expr(username == ^arg(:username))
    end
  end

  validations do
    validate match(:email, ~r/^[^\s@]+@[^\s@]+\.[^\s@]+$/)
    validate match(:username, ~r/^[a-z0-9_]{3,32}$/)
  end

  attributes do
    uuid_primary_key :id

    attribute :email, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 254
    end

    attribute :username, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 32
    end

    attribute :hashed_password, :string do
      allow_nil? false
      public? true
      sensitive? true
    end

    attribute :role, :atom do
      allow_nil? false
      public? true
      default :user
      constraints one_of: [:user, :admin]
    end

    timestamps()
  end

  relationships do
    has_one :actor, SpaceMe.Federation.Actor, destination_attribute: :user_id
  end

  identities do
    identity :unique_email, [:email]
    identity :unique_username, [:username]
  end
end
