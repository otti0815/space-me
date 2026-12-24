defmodule SpaceMe.Federation.InboxMessage do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Federation,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "inbox_messages"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:activity_uri, :payload, :processed_at]
      require_attributes [:activity_uri, :payload]
    end

    update :update do
      accept [:processed_at]
    end

    read :by_activity_uri do
      argument :activity_uri, :string, allow_nil?: false
      filter expr(activity_uri == ^arg(:activity_uri))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :activity_uri, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 2048
    end

    attribute :payload, :map do
      allow_nil? false
      public? true
    end

    attribute :processed_at, :utc_datetime do
      public? true
    end

    timestamps()
  end

  identities do
    identity :unique_activity_uri, [:activity_uri]
  end
end
