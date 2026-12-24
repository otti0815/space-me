defmodule SpaceMe.Moderation.DomainBlock do
  use Ash.Resource,
    otp_app: :space_me,
    domain: SpaceMe.Moderation,
    data_layer: AshPostgres.DataLayer

  postgres do
    table "domain_blocks"
    repo SpaceMe.Repo
  end

  actions do
    defaults [:read, :destroy]

    create :create do
      accept [:domain, :reason]
      require_attributes [:domain]
    end

    read :by_domain do
      argument :domain, :string, allow_nil?: false
      filter expr(domain == ^arg(:domain))
    end
  end

  validations do
    validate match(:domain, ~r/^[a-z0-9.-]+\.[a-z]{2,}$/)
  end

  attributes do
    uuid_primary_key :id

    attribute :domain, :string do
      allow_nil? false
      public? true
      constraints allow_empty?: false, max_length: 255
    end

    attribute :reason, :string do
      allow_nil? false
      public? true
      default ""
      constraints allow_empty?: true, max_length: 1000
    end

    timestamps()
  end

  identities do
    identity :unique_domain, [:domain]
  end
end
