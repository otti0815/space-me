defmodule SpaceMe.Social do
  use Ash.Domain,
    otp_app: :space_me

  resources do
    resource SpaceMe.Social.Post
    resource SpaceMe.Social.Media
    resource SpaceMe.Social.Follow
    resource SpaceMe.Social.Like
    resource SpaceMe.Social.Boost
    resource SpaceMe.Social.GuestbookEntry
    resource SpaceMe.Social.TopFriend
    resource SpaceMe.Social.Notification
  end
end
