defmodule SpaceMe.Social.Notification do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "notifications"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:recipient_id, :actor_id, :post_id, :kind]
      require_attributes [:recipient_id, :actor_id, :kind]
    end

    update :update do
      accept [:read_at]
    end

    read :for_recipient do
      argument :recipient_id, :uuid, allow_nil?: false
      filter expr(recipient_id == ^arg(:recipient_id))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :recipient_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :actor_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :post_id, :uuid do
      public? true
    end

    attribute :kind, :atom do
      allow_nil? false
      public? true
      constraints one_of: [:follow, :like, :boost, :reply, :guestbook, :mention]
    end

    attribute :read_at, :utc_datetime do
      public? true
    end

    timestamps()
  end

  relationships do
    belongs_to :recipient, SpaceMe.Federation.Actor,
      source_attribute: :recipient_id,
      define_attribute?: false

    belongs_to :actor, SpaceMe.Federation.Actor,
      source_attribute: :actor_id,
      define_attribute?: false

    belongs_to :post, SpaceMe.Social.Post,
      source_attribute: :post_id,
      define_attribute?: false
  end
end
