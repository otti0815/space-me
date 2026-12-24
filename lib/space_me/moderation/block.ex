defmodule SpaceMe.Moderation.Block do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Moderation,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "blocks"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:owner_id, :target_id]
      require_attributes [:owner_id, :target_id]
    end

    read :between do
      argument :owner_id, :uuid, allow_nil?: false
      argument :target_id, :uuid, allow_nil?: false
      filter expr(owner_id == ^arg(:owner_id) and target_id == ^arg(:target_id))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :owner_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :target_id, :uuid do
      allow_nil? false
      public? true
    end

    timestamps()
  end

  relationships do
    belongs_to :owner, SpaceMe.Federation.Actor,
      source_attribute: :owner_id,
      define_attribute?: false

    belongs_to :target, SpaceMe.Federation.Actor,
      source_attribute: :target_id,
      define_attribute?: false
  end

  identities do
    identity :unique_pair, [:owner_id, :target_id]
  end
end
