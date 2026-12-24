defmodule SpaceMeWeb.Router do
  use SpaceMeWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_flash
    plug :put_root_layout, html: {SpaceMeWeb.Layouts, :root}
    plug :put_layout, html: {SpaceMeWeb.Layouts, :app}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug SpaceMeWeb.UserAuth, :fetch_current_user
  end

  pipeline :auth do
    plug SpaceMeWeb.UserAuth, :require_user
  end

  pipeline :admin do
    plug SpaceMeWeb.UserAuth, :require_admin
  end

  pipeline :activitypub do
    plug :put_secure_browser_headers
  end

  scope "/", SpaceMeWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/explore", PageController, :explore
    get "/register", SessionController, :new_registration
    post "/register", SessionController, :create_registration
    get "/login", SessionController, :new_session
    post "/login", SessionController, :create_session
    delete "/logout", SessionController, :delete_session
    get "/users/:username", ProfileController, :show
    get "/posts/:id", PostController, :show
    get "/media/:id/content", MediaController, :content
  end

  scope "/", SpaceMeWeb do
    pipe_through [:browser, :auth]

    get "/notifications", PageController, :notifications
    get "/settings/profile", SettingsController, :edit
    patch "/settings/profile", SettingsController, :update
    patch "/settings/top-friends", SettingsController, :update_top_friends
    post "/posts", PostController, :create
    delete "/posts/:id", PostController, :delete
    post "/posts/:id/like", PostController, :like
    post "/posts/:id/boost", PostController, :boost
    post "/posts/:id/report", PostController, :report
    post "/users/:username/follow", ProfileController, :follow
    delete "/users/:username/follow", ProfileController, :unfollow
    post "/users/:username/guestbook", ProfileController, :guestbook
    post "/users/:username/report", ProfileController, :report
    post "/users/:username/block", ProfileController, :block
    delete "/users/:username/block", ProfileController, :unblock
    post "/users/:username/mute", ProfileController, :mute
    delete "/users/:username/mute", ProfileController, :unmute
    post "/follows/remote", FollowController, :create
  end

  scope "/admin", SpaceMeWeb do
    pipe_through [:browser, :auth, :admin]

    get "/", AdminController, :index
    patch "/settings", AdminController, :update_settings
    post "/invites", AdminController, :create_invite
    patch "/reports/:id", AdminController, :update_report
    post "/domain-blocks", AdminController, :create_domain_block
    delete "/domain-blocks/:id", AdminController, :delete_domain_block
  end

  scope "/ap", SpaceMeWeb do
    pipe_through :activitypub

    get "/actors/:username", ActivityPubController, :actor
    get "/actors/:username/outbox", ActivityPubController, :outbox
    get "/actors/:username/outbox/page", ActivityPubController, :outbox_page
    get "/actors/:username/followers", ActivityPubController, :followers
    post "/actors/:username/inbox", ActivityPubController, :inbox
    post "/inbox", ActivityPubController, :inbox
    get "/posts/:id", ActivityPubController, :post
    get "/posts/:id/activity", ActivityPubController, :post_activity
    get "/follows/:id", ActivityPubController, :follow
    get "/likes/:id", ActivityPubController, :like
    get "/boosts/:id", ActivityPubController, :boost
  end

  scope "/", SpaceMeWeb do
    pipe_through :activitypub

    get "/.well-known/webfinger", ActivityPubController, :webfinger
    get "/.well-known/nodeinfo", NodeinfoController, :discovery
    get "/nodeinfo/2.1", NodeinfoController, :show
    get "/healthz", HealthController, :show
  end
end
