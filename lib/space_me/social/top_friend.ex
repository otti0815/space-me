defmodule SpaceMe.Social.TopFriend do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "top_friends"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:owner_id, :friend_id, :position]
      require_attributes [:owner_id, :friend_id, :position]
    end

    read :for_owner do
      argument :owner_id, :uuid, allow_nil?: false
      filter expr(owner_id == ^arg(:owner_id))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :owner_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :friend_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :position, :integer do
      allow_nil? false
      public? true
      constraints min: 1, max: 8
    end

    timestamps()
  end

  relationships do
    belongs_to :owner, SpaceMe.Federation.Actor,
      source_attribute: :owner_id,
      define_attribute?: false

    belongs_to :friend, SpaceMe.Federation.Actor,
      source_attribute: :friend_id,
      define_attribute?: false
  end

  identities do
    identity :unique_owner_friend, [:owner_id, :friend_id]
    identity :unique_owner_position, [:owner_id, :position]
  end
end
