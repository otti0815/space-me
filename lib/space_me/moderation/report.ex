defmodule SpaceMe.Moderation.Report do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Moderation,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "reports"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:reporter_id, :reported_id, :post_id, :reason, :details]
      require_attributes [:reporter_id, :reported_id, :reason]
    end

    update :update do
      accept [:status]
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :reporter_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :reported_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :post_id, :uuid do
      public? true
    end

    attribute :reason, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 200
    end

    attribute :details, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 4000
    end

    attribute :status, :atom do
      allow_nil? false
      public? true
      default :open
      constraints one_of: [:open, :resolved, :dismissed]
    end

    timestamps()
  end

  relationships do
    belongs_to :reporter, SpaceMe.Federation.Actor,
      source_attribute: :reporter_id,
      define_attribute?: false

    belongs_to :reported, SpaceMe.Federation.Actor,
      source_attribute: :reported_id,
      define_attribute?: false

    belongs_to :post, SpaceMe.Social.Post,
      source_attribute: :post_id,
      define_attribute?: false
  end
end
