defmodule OctomoctoWeb.AchievementComponents do
  @moduledoc """
  The badges of the achievements (see `Octomocto.Achievements`).

  A badge is a medal that hangs from a ribbon. The metal shows how
  difficult the achievement is, and the picture in the middle shows which
  one it is. A new achievement needs a metal in `metal/1` and a picture in
  `picture/1`.
  """
  use Phoenix.Component

  import OctomoctoWeb.CoreComponents, only: [icon: 1]

  @bronze %{rim: "#C97B45", shine: "#F0B488", line: "#8A4B22"}
  @gold %{rim: "#EFB02E", shine: "#FFE08A", line: "#A56E0C"}

  attr :id, :string, required: true, doc: "the id of the achievement"

  attr :state, :atom,
    values: [:earned, :claimable, :locked],
    default: :earned,
    doc: "a claimable badge has a small lock, a locked one is gray"

  attr :class, :any, default: "size-10"

  @doc "The medal of an achievement. It is decoration: the name is next to it."
  def achievement_badge(assigns) do
    assigns = assign(assigns, :metal, metal(assigns.id))

    ~H"""
    <span class={["relative block shrink-0", @class]} aria-hidden="true">
      <svg viewBox="0 0 100 100" class={["size-full", @state == :locked && "opacity-40 grayscale"]}>
        <%!-- The ribbon goes through a slot in the rim: one part is behind the medal --%>
        <path d="M80 0H58L39 37.5H61Z" fill="#14799B" />
        <path d="M72.5 0H65.5L46.5 36H53.5Z" fill="#D3EFF9" fill-opacity=".55" />
        <g transform="translate(50 65)">
          <circle r="34.5" fill={@metal.line} />
          <circle r="33" fill={@metal.rim} />
          <g fill="none" stroke={@metal.shine} stroke-width="3.2" stroke-linecap="round">
            <path d="M-29.1 6.2A29.75 29.75 0 0 1-18.3-23.4" />
            <path d="M29.1-6.2A29.75 29.75 0 0 1 14.9 25.75" opacity=".55" />
          </g>
          <circle r="27" fill="#171532" />
          <.picture id={@id} />
          <circle r="27" fill="none" stroke={@metal.line} stroke-width="1.5" />
          <path
            d="M-13-26.6A29.6 29.6 0 0 1 13-26.6"
            fill="none"
            stroke="#171532"
            stroke-width="2.6"
            stroke-linecap="round"
          />
        </g>
        <%!-- The other part is in front of the rim, and ends in the slot --%>
        <path d="M20 0H42L61 37.5A29.6 29.6 0 0 0 39 37.5Z" fill="#1A9FCB" />
        <path d="M27.5 0H34.5L53.5 35.6A29.6 29.6 0 0 0 46.5 35.6Z" fill="#D3EFF9" />
      </svg>
      <span
        :if={@state == :claimable}
        class="absolute -end-1 -bottom-1 flex size-[35%] items-center justify-center rounded-full bg-white text-octo-indigo shadow-sm ring-1 ring-base-content/10 dark:bg-base-300 dark:text-octo-indigo-light"
      >
        <.icon name="hero-lock-closed-mini" class="size-3/5" />
      </span>
    </span>
    """
  end

  defp metal("testing-the-waters"), do: @bronze
  defp metal("grand-tour"), do: @gold

  attr :id, :string, required: true

  # The center of the medal is at 0, 0, and a picture has a radius of 23.5.
  # A lifebuoy.
  defp picture(%{id: "testing-the-waters"} = assigns) do
    ~H"""
    <g transform="scale(1.09)" fill="none" stroke-width="12">
      <circle r="15.5" stroke="#FFF6EC" />
      <circle r="15.5" stroke="#F26A1B" stroke-dasharray="11.2 13.15" transform="rotate(24.3)" />
    </g>
    """
  end

  # A globe. The last circle covers the land that goes out of the globe: a
  # clip path needs an id, and one page can show the same badge many times.
  defp picture(%{id: "grand-tour"} = assigns) do
    ~H"""
    <circle r="23.5" fill="#1A9FCB" />
    <g transform="scale(1.38)" fill="#5DB96B">
      <path d="M-6.5-3Q-3-5.2 1-4.2Q5-4.5 7-1.5L10.5 1.2Q8.5 3 7.5 5.5Q6.5 10.5 3.5 12.5Q.5 12.5 .3 8.5Q.3 5.5-1.5 4Q-6 4.5-8 1.5Q-8.5-1-6.5-3Z" />
      <path d="M-6.5-7.5Q-5-11.5-1-12.5Q4-17 10-15L17-8V-3Q14-1 12-4Q9-7.5 5.5-6.8Q3-8 .5-7Q-3-5.8-6.5-7.5Z" />
      <path d="M-17.6-2Q-13-1-11.5 3Q-12 8-15 10.5L-17.6 5Z" />
    </g>
    <circle r="25.15" fill="none" stroke="#171532" stroke-width="3.3" />
    """
  end
end
