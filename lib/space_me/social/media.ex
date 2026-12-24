defmodule SpaceMe.Social.Media do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "media"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [
        :owner_id,
        :post_id,
        :kind,
        :usage,
        :url,
        :storage_path,
        :media_type,
        :alt,
        :title,
        :external_url,
        :byte_size
      ]

      require_attributes [:owner_id, :kind, :media_type]
    end

    update :update do
      accept [:post_id, :url, :alt, :title, :external_url]
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :owner_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :post_id, :uuid do
      public? true
    end

    attribute :kind, :atom do
      allow_nil? false
      public? true
      constraints one_of: [:image, :audio]
    end

    attribute :usage, :atom do
      allow_nil? false
      public? true
      default :post
      constraints one_of: [:post, :avatar, :banner, :profile_track]
    end

    attribute :url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :storage_path, :string do
      public? true
      sensitive? true
    end

    attribute :media_type, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 100
    end

    attribute :alt, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 1000
    end

    attribute :title, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 200
    end

    attribute :external_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :byte_size, :integer do
      allow_nil? false
      public? true
      default 0
    end

    timestamps()
  end

  relationships do
    belongs_to :owner, SpaceMe.Federation.Actor,
      source_attribute: :owner_id,
      define_attribute?: false

    belongs_to :post, SpaceMe.Social.Post,
      source_attribute: :post_id,
      define_attribute?: false
  end
end
