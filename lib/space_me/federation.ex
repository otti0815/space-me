defmodule SpaceMe.Federation do
  use Ash.Domain,
    otp_app: :space_me

  resources do
    resource SpaceMe.Federation.Actor
    resource SpaceMe.Federation.InboxMessage
  end
end
