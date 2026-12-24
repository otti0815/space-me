defmodule SpaceMeWeb.SocialComponents do
  use Phoenix.Component
  use SpaceMeWeb, :verified_routes

  import Phoenix.Controller, only: [get_csrf_token: 0]

  attr :actor, :map, required: true
  attr :size, :integer, default: 48

  def avatar(assigns) do
    ~H"""
    <a href={actor_href(@actor)} class="avatar" style={"--avatar-size: #{@size}px"}>
      <img :if={@actor.avatar_url} src={@actor.avatar_url} alt="" referrerpolicy="no-referrer" />
      <span :if={!@actor.avatar_url} aria-hidden="true">{@actor |> display_name() |> String.first()}</span>
      <span class="sr-only">{display_name(@actor)}</span>
    </a>
    """
  end

  attr :entry, :map, required: true
  attr :current_actor, :map, default: nil
  attr :return_to, :string, default: nil

  def post_card(assigns) do
    assigns = assign(assigns, :post, assigns.entry.post)

    ~H"""
    <article class="post-card" id={"post-#{@post.id}"}>
      <header class="post-header">
        <.avatar actor={@post.author} size={44} />
        <div class="post-byline">
          <a href={actor_href(@post.author)} class="post-author">{display_name(@post.author)}</a>
          <span class="post-handle">@{@post.author.username}@{@post.author.domain}</span>
        </div>
        <div class="post-meta">
          <span class="visibility">{@post.visibility}</span>
          <time datetime={DateTime.to_iso8601(@post.inserted_at)}>{Date.to_string(
            DateTime.to_date(@post.inserted_at)
          )}</time>
        </div>
      </header>

      <details :if={@post.content_warning != ""} class="content-warning">
        <summary>{@post.content_warning}</summary>
        <div class="post-content">{@post.content}</div>
      </details>
      <div :if={@post.content_warning == ""} class="post-content">{@post.content}</div>

      <div :if={@post.media != []} class="post-media">
        <figure :for={media <- @post.media}>
          <img
            :if={media.kind == :image}
            src={SpaceMe.URLs.media_url(media)}
            alt={media.alt}
            loading="lazy"
            referrerpolicy="no-referrer"
          />
          <audio
            :if={media.kind == :audio}
            controls
            preload="none"
            src={SpaceMe.URLs.media_url(media)}
          >
            <a href={SpaceMe.URLs.media_url(media)}>{presence(media.title, "Play audio")}</a>
          </audio>
          <figcaption :if={media.alt != ""}>{media.alt}</figcaption>
        </figure>
      </div>

      <footer class="post-actions">
        <a href={post_href(@post)} aria-label="View post">💬 Reply</a>
        <form method="post" action={action_path(@post, "like")}>
          <.csrf />
          <input type="hidden" name="return_to" value={@return_to || post_href(@post)} />
          <button type="submit" class="link-button">{if @entry.liked, do: "💖 Unlike", else: "🤍 Like"} ({@entry.like_count})</button>
        </form>
        <form method="post" action={action_path(@post, "boost")}>
          <.csrf />
          <input type="hidden" name="return_to" value={@return_to || post_href(@post)} />
          <button type="submit" class="link-button">{if @entry.boosted,
            do: "🔁 Unboost",
            else: "🔁 Boost"} ({@entry.boost_count})</button>
        </form>
        <form
          :if={@current_actor && @current_actor.id == @post.author_id}
          method="post"
          action={"/posts/#{@post.id}"}
        >
          <.csrf />
          <input type="hidden" name="_method" value="delete" />
          <button type="submit" class="link-button danger">Delete</button>
        </form>
      </footer>
    </article>
    """
  end

  attr :current_actor, :map, required: true
  attr :reply_to, :map, default: nil
  attr :content, :string, default: ""

  def compose(assigns) do
    ~H"""
    <form class="compose-panel" method="post" action="/posts" enctype="multipart/form-data">
      <.csrf />
      <input :if={@reply_to} type="hidden" name="reply_to_id" value={@reply_to.id} />
      <label for="post-content">{if @reply_to, do: "Write a reply", else: "Transmit something"}</label>
      <textarea id="post-content" name="content" rows="4" maxlength="5000" required>{@content}</textarea>
      <div class="form-row">
        <input
          type="text"
          name="content_warning"
          placeholder="Content warning (optional)"
          maxlength="200"
        />
        <select name="visibility" aria-label="Post visibility">
          <option value="public">Public</option>
          <option value="unlisted">Unlisted</option>
          <option value="followers">Followers only</option>
        </select>
      </div>
      <div class="form-row">
        <input type="file" name="media[]" accept="image/*,audio/*" multiple />
        <input
          type="text"
          name="media_alt[]"
          placeholder="Alt text for the first image"
          maxlength="1000"
        />
      </div>
      <button class="button primary" type="submit">Publish ✦</button>
    </form>
    """
  end

  attr :actor, :map, required: true

  def player(assigns) do
    ~H"""
    <aside class="persistent-player" aria-label="Profile music player">
      <div class="player-copy">
        <span class="player-label">NOW PLAYING</span>
        <strong>{presence(@actor.profile_song_title, "Untitled track")}</strong>
      </div>
      <audio
        id="space-me-player"
        controls
        preload="metadata"
        src={@actor.profile_song_url}
        data-persistent-player
        data-track-url={@actor.profile_song_url}
      >
        <a href={@actor.profile_song_url}>Play profile track</a>
      </audio>
      <a
        :if={@actor.profile_song_external_url}
        href={@actor.profile_song_external_url}
        rel="noopener noreferrer"
      >
        Track page ↗
      </a>
    </aside>
    """
  end

  def csrf(assigns) do
    ~H"""
    <input type="hidden" name="_csrf_token" value={get_csrf_token()} />
    """
  end

  def actor_href(%{is_local: true, username: username}),
    do: "/users/" <> URI.encode_www_form(username)

  def actor_href(%{uri: uri}), do: uri

  def post_href(%{remote_uri: nil, id: id}), do: "/posts/" <> id
  def post_href(%{remote_uri: uri}), do: uri

  def action_path(post, action), do: "/posts/" <> post.id <> "/" <> action

  def display_name(actor), do: presence(actor.display_name, actor.username)

  def theme_variables(actor) do
    font =
      case actor.font_family do
        :serif -> "Georgia, serif"
        :monospace -> "'Courier New', monospace"
        :rounded -> "'Trebuchet MS', sans-serif"
        _ -> "system-ui, sans-serif"
      end

    "--profile-accent: #{actor.accent_color}; --profile-bg: #{actor.background_color}; --profile-text: #{actor.text_color}; --profile-font: #{font}"
  end

  defp presence("", fallback), do: fallback
  defp presence(nil, fallback), do: fallback
  defp presence(value, _), do: value
end
