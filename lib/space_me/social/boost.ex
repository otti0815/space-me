defmodule SpaceMe.Social.Boost do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "boosts"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:actor_id, :post_id, :remote_activity_uri]
      require_attributes [:actor_id, :post_id]
    end

    read :between do
      argument :actor_id, :uuid, allow_nil?: false
      argument :post_id, :uuid, allow_nil?: false
      filter expr(actor_id == ^arg(:actor_id) and post_id == ^arg(:post_id))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :actor_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :post_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :remote_activity_uri, :string do
      public? true
      constraints max_length: 2048
    end

    timestamps()
  end

  relationships do
    belongs_to :actor, SpaceMe.Federation.Actor,
      source_attribute: :actor_id,
      define_attribute?: false

    belongs_to :post, SpaceMe.Social.Post,
      source_attribute: :post_id,
      define_attribute?: false
  end

  identities do
    identity :unique_pair, [:actor_id, :post_id]
    identity :unique_remote_activity_uri, [:remote_activity_uri]
  end
end
