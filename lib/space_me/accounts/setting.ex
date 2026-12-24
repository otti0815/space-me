defmodule SpaceMe.Accounts.Setting do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Accounts,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "settings"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:key, :value]
      require_attributes [:key]
    end

    update :update do
      accept [:value]
    end

    read :by_key do
      argument :key, :string, allow_nil?: false
      filter expr(key == ^arg(:key))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :key, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 100
    end

    attribute :value, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 4000
    end

    timestamps()
  end

  identities do
    identity :unique_key, [:key]
  end
end
