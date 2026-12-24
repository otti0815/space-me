defmodule SpaceMe.Social.Post do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "posts"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [
        :author_id,
        :reply_to_id,
        :content,
        :content_warning,
        :visibility,
        :remote_uri,
        :published_at
      ]

      require_attributes [:author_id, :content]
    end

    update :update do
      accept [:content, :content_warning, :visibility, :deleted_at]
    end

    read :by_remote_uri do
      argument :remote_uri, :string, allow_nil?: false
      filter expr(remote_uri == ^arg(:remote_uri))
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :author_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :reply_to_id, :uuid do
      public? true
    end

    attribute :content, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 5000
    end

    attribute :content_warning, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 200
    end

    attribute :visibility, :atom do
      allow_nil? false
      public? true
      default :public
      constraints one_of: [:public, :unlisted, :followers]
    end

    attribute :remote_uri, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :published_at, :utc_datetime_usec do
      public? true
    end

    attribute :deleted_at, :utc_datetime do
      public? true
    end

    timestamps()
  end

  relationships do
    belongs_to :author, SpaceMe.Federation.Actor,
      source_attribute: :author_id,
      define_attribute?: false

    belongs_to :reply_to, SpaceMe.Social.Post,
      source_attribute: :reply_to_id,
      define_attribute?: false

    has_many :media, SpaceMe.Social.Media, destination_attribute: :post_id
    has_many :likes, SpaceMe.Social.Like, destination_attribute: :post_id
    has_many :boosts, SpaceMe.Social.Boost, destination_attribute: :post_id
  end

  identities do
    identity :unique_remote_uri, [:remote_uri]
  end
end
