defmodule SpaceMe.Federation.Actor do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Federation,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "actors"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [
        :uri,
        :username,
        :domain,
        :display_name,
        :bio,
        :inbox_url,
        :shared_inbox_url,
        :public_key_pem,
        :private_key_pem,
        :is_local,
        :user_id,
        :avatar_url,
        :banner_url,
        :profile_song_url,
        :profile_song_title,
        :profile_song_external_url,
        :accent_color,
        :background_color,
        :text_color,
        :font_family,
        :layout
      ]

      require_attributes [:uri, :username, :domain]
    end

    update :update do
      require_atomic? false

      accept [
        :display_name,
        :bio,
        :inbox_url,
        :shared_inbox_url,
        :public_key_pem,
        :private_key_pem,
        :avatar_url,
        :banner_url,
        :profile_song_url,
        :profile_song_title,
        :profile_song_external_url,
        :accent_color,
        :background_color,
        :text_color,
        :font_family,
        :layout,
        :deleted_at
      ]
    end

    read :by_uri do
      argument :uri, :string, allow_nil?: false
      filter expr(uri == ^arg(:uri))
    end

    read :local_by_username do
      argument :username, :string, allow_nil?: false
      filter expr(username == ^arg(:username) and is_local == true)
    end
  end

  validations do
    validate match(:uri, ~r/^https?:\/\//)
    validate match(:username, ~r/^[a-zA-Z0-9_.-]{1,64}$/)
    validate match(:accent_color, ~r/^#[0-9a-fA-F]{6}$/)
    validate match(:background_color, ~r/^#[0-9a-fA-F]{6}$/)
    validate match(:text_color, ~r/^#[0-9a-fA-F]{6}$/)
  end

  attributes do
    uuid_primary_key :id

    attribute :uri, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 2048
    end

    attribute :username, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 64
    end

    attribute :domain, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 255
    end

    attribute :display_name, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 100
    end

    attribute :bio, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 5000
    end

    attribute :inbox_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :shared_inbox_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :public_key_pem, :string do
      public? true
      sensitive? true
    end

    attribute :private_key_pem, :string do
      public? true
      sensitive? true
    end

    attribute :is_local, :boolean do
      allow_nil? false
      public? true
      default false
    end

    attribute :user_id, :uuid do
      public? true
    end

    attribute :avatar_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :banner_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :profile_song_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :profile_song_title, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 200
    end

    attribute :profile_song_external_url, :string do
      public? true
      constraints max_length: 2048
    end

    attribute :accent_color, :string do
      allow_nil? false
      public? true
      default "#ff4fd8"
      constraints allow_empty?: false, max_length: 7
    end

    attribute :background_color, :string do
      allow_nil? false
      public? true
      default "#10152f"
      constraints allow_empty?: false, max_length: 7
    end

    attribute :text_color, :string do
      allow_nil? false
      public? true
      default "#f7f5ff"
      constraints allow_empty?: false, max_length: 7
    end

    attribute :font_family, :atom do
      allow_nil? false
      public? true
      default :system
      constraints one_of: [:system, :serif, :monospace, :rounded]
    end

    attribute :layout, :atom do
      allow_nil? false
      public? true
      default :cosmic
      constraints one_of: [:cosmic, :console, :bedroom]
    end

    attribute :deleted_at, :utc_datetime do
      public? true
    end

    timestamps()
  end

  relationships do
    belongs_to :user, SpaceMe.Accounts.User,
      source_attribute: :user_id,
      define_attribute?: false

    has_many :posts, SpaceMe.Social.Post, destination_attribute: :author_id
    has_many :media, SpaceMe.Social.Media, destination_attribute: :owner_id

    has_many :follows_as_follower, SpaceMe.Social.Follow, destination_attribute: :follower_id

    has_many :follows_as_followed, SpaceMe.Social.Follow, destination_attribute: :followed_id

    has_many :guestbook_entries, SpaceMe.Social.GuestbookEntry, destination_attribute: :profile_id

    has_many :top_friends, SpaceMe.Social.TopFriend, destination_attribute: :owner_id
  end

  identities do
    identity :unique_uri, [:uri]
    identity :unique_username_per_domain, [:username, :domain]
    identity :unique_user, [:user_id]
  end
end
