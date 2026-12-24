defmodule SpaceMe.RateLimitTest do
  use ExUnit.Case, async: false

  alias SpaceMe.RateLimit

  test "limits calls inside a fixed window" do
    key = "test-#{System.unique_integer([:positive])}"
    assert RateLimit.allowed?(key, 2, 60_000)
    assert RateLimit.allowed?(key, 2, 60_000)
    refute RateLimit.allowed?(key, 2, 60_000)
  end
end
