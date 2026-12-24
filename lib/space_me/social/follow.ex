defmodule SpaceMe.Social.Follow do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "follows"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:follower_id, :followed_id, :status, :remote_activity_uri]
      require_attributes [:follower_id, :followed_id]
    end

    update :update do
      accept [:status, :remote_activity_uri]
    end

    read :between do
      argument :follower_id, :uuid, allow_nil?: false
      argument :followed_id, :uuid, allow_nil?: false

      filter expr(follower_id == ^arg(:follower_id) and followed_id == ^arg(:followed_id))
    end

    read :by_remote_activity_uri do
      argument :remote_activity_uri, :string, allow_nil?: false
      filter expr(remote_activity_uri == ^arg(:remote_activity_uri))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :follower_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :followed_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :status, :atom do
      allow_nil? false
      public? true
      default :accepted
      constraints one_of: [:pending, :accepted]
    end

    attribute :remote_activity_uri, :string do
      public? true
      constraints max_length: 2048
    end

    timestamps()
  end

  relationships do
    belongs_to :follower, SpaceMe.Federation.Actor,
      source_attribute: :follower_id,
      define_attribute?: false

    belongs_to :followed, SpaceMe.Federation.Actor,
      source_attribute: :followed_id,
      define_attribute?: false
  end

  identities do
    identity :unique_pair, [:follower_id, :followed_id]
    identity :unique_remote_activity_uri, [:remote_activity_uri]
  end
end
