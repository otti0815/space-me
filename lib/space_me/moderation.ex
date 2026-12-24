defmodule SpaceMe.Moderation do
  use Ash.Domain,
    otp_app: :space_me

  resources do
    resource SpaceMe.Moderation.Report
    resource SpaceMe.Moderation.Block
    resource SpaceMe.Moderation.Mute
    resource SpaceMe.Moderation.DomainBlock
  end
end
