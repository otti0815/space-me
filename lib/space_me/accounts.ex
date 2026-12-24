defmodule SpaceMe.Accounts do
  use Ash.Domain,
    otp_app: :space_me

  resources do
    resource SpaceMe.Accounts.User
    resource SpaceMe.Accounts.Setting
    resource SpaceMe.Accounts.Invite
  end
end
