defmodule SpaceMe.Accounts.Invite do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Accounts,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "invites"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:code, :created_by_id, :expires_at]
      require_attributes [:code]
    end

    update :redeem do
      accept [:used_by_id, :used_at]
    end

    read :by_code do
      argument :code, :string, allow_nil?: false
      filter expr(code == ^arg(:code))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :code, :string do
      allow_nil? false
      public? true
      sensitive? true
      constraints allow_empty?: false, max_length: 128
    end

    attribute :created_by_id, :uuid do
      public? true
    end

    attribute :used_by_id, :uuid do
      public? true
    end

    attribute :expires_at, :utc_datetime do
      public? true
    end

    attribute :used_at, :utc_datetime do
      public? true
    end

    timestamps()
  end

  relationships do
    belongs_to :created_by, SpaceMe.Accounts.User,
      source_attribute: :created_by_id,
      define_attribute?: false

    belongs_to :used_by, SpaceMe.Accounts.User,
      source_attribute: :used_by_id,
      define_attribute?: false
  end

  identities do
    identity :unique_code, [:code]
  end
end
