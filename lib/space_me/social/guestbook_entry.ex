defmodule SpaceMe.Social.GuestbookEntry do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Social,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "guestbook_entries"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:profile_id, :author_id, :body]
      require_attributes [:profile_id, :author_id, :body]
    end
  end

  attributes do
    uuid_primary_key :id

    attribute :profile_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :author_id, :uuid do
      allow_nil? false
      public? true
    end

    attribute :body, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 2000
    end

    timestamps()
  end

  relationships do
    belongs_to :profile, SpaceMe.Federation.Actor,
      source_attribute: :profile_id,
      define_attribute?: false

    belongs_to :author, SpaceMe.Federation.Actor,
      source_attribute: :author_id,
      define_attribute?: false
  end
end
