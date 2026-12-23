defmodule OctomoctoWeb.Locale do
  @moduledoc """
  The languages of the pages. An English page has no prefix. A page in a
  different language has the language as the prefix, for example
  `/pt/memory`.

  Only some games have translations. The router sends a prefixed URL of a
  game without translations to the English page (see
  `OctomoctoWeb.LocaleController`). A text without a translation stays in
  English, so a translation can be partial.

  As a plug, it sets the language for the request. As an `on_mount` hook,
  it sets the language for the LiveView. Each one assigns `:locale`.
  """
  import Plug.Conn

  @names %{
    "en" => "English",
    "pt" => "Português",
    "de" => "Deutsch",
    "ru" => "Русский",
    "fr" => "Français",
    "uk" => "Українська",
    "pl" => "Polski",
    "it" => "Italiano",
    "es" => "Español",
    "ja" => "日本語",
    "tr" => "Türkçe",
    "ar" => "العربية",
    "zh" => "繁體中文",
    "id" => "Bahasa Indonesia",
    "ko" => "한국어"
  }

  # The value of the `lang` attribute. The Portuguese translations are
  # Brazilian. The Chinese translations are in Traditional Chinese, as in
  # Taiwan.
  @html_langs %{
    "en" => "en",
    "pt" => "pt-BR",
    "de" => "de",
    "ru" => "ru",
    "fr" => "fr",
    "uk" => "uk",
    "pl" => "pl",
    "it" => "it",
    "es" => "es",
    "ja" => "ja",
    "tr" => "tr",
    "ar" => "ar",
    "zh" => "zh-Hant",
    "id" => "id",
    "ko" => "ko"
  }

  # The languages that are written from right to left
  @rtl_locales ["ar"]

  # The games with translations, by language
  @games %{
    "pt" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "de" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "ru" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "fr" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "uk" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "pl" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "it" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "es" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "ja" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "tr" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "ar" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "zh" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "id" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"],
    "ko" => ["memory", "echo", "set", "trains", "whack", "nimble-mosaic", "sudoku", "graze"]
  }

  def init(locale), do: locale

  def call(conn, locale) do
    Gettext.put_locale(OctomoctoWeb.Gettext, locale)
    assign(conn, :locale, locale)
  end

  def on_mount(locale, _params, _session, socket) do
    Gettext.put_locale(OctomoctoWeb.Gettext, locale)
    {:cont, Phoenix.Component.assign(socket, :locale, locale)}
  end

  @doc "The value of the `lang` attribute for the language of the process."
  def html_lang, do: Map.fetch!(@html_langs, Gettext.get_locale(OctomoctoWeb.Gettext))

  @doc """
  The language of a `lang` attribute of a page (see `html_lang/0`), for
  example "pt" for "pt-BR". "en" for an unknown value.
  """
  def from_html_lang(lang) do
    Enum.find_value(@html_langs, "en", fn {locale, html_lang} ->
      if html_lang == lang, do: locale
    end)
  end

  @doc "The value of the `dir` attribute for the language of the process."
  def html_dir,
    do: if(Gettext.get_locale(OctomoctoWeb.Gettext) in @rtl_locales, do: "rtl", else: "ltr")

  @doc "The languages other than English."
  def other_locales, do: Map.keys(@names) -- ["en"]

  @doc """
  The path in the language, for example `/pt/memory` for `/memory`. The
  front page in a language has no slash at the end, for example `/pt` and
  `/pt?tag=memory`.
  """
  def path("en", path), do: path
  def path(locale, "/"), do: "/" <> locale
  def path(locale, "/?" <> query), do: "/" <> locale <> "?" <> query
  def path(locale, path), do: "/" <> locale <> path

  @doc "True when the game has translations in the language. English is always true."
  def translated?("en", _game), do: true
  def translated?(locale, game), do: game in Map.get(@games, locale, [])

  @doc "The path of the page of a game in the language, or in English when the game has no translations."
  def game_path(locale, %{id: id, path: path}) do
    if translated?(locale, id), do: path(locale, path), else: path
  end

  @doc """
  The links to the same page in each language of the game, for the
  language switcher. The `path` is the English path of the page.
  """
  def languages(game, current, path) do
    for locale <- locales(game) do
      %{
        locale: locale,
        name: Map.fetch!(@names, locale),
        path: path(locale, path),
        current: locale == current
      }
    end
  end

  @doc """
  The URLs of the same page in each language of the game, for search
  engines, as `{hreflang, url}`. English is also the default. The hreflang
  is "pt" and not "pt-BR", because the page is for the readers of all
  regions, as in `OctomoctoWeb.LocaleRedirect`.
  """
  def alternate_urls(game, path) do
    base = OctomoctoWeb.Endpoint.url()

    Enum.map(locales(game), &{&1, base <> path(&1, path)}) ++
      [{"x-default", base <> path}]
  end

  @doc """
  The hreflang links of `alternate_urls/2`, but only when `uri` is the
  `canonical_url`. A URL with a query or a tab URL is a duplicate of the
  canonical page, so it gets only the canonical link. Only the path and
  the query are compared, because the host of `uri` can be different.
  """
  def alternate_urls(uri, canonical_url, game, path) do
    %URI{path: request_path, query: query} = URI.parse(uri)

    if query in [nil, ""] and request_path == URI.parse(canonical_url).path,
      do: alternate_urls(game, path),
      else: []
  end

  @pt_months ~w(jan. fev. mar. abr. mai. jun. jul. ago. set. out. nov. dez.)

  @de_months ~w(Jan. Feb. März Apr. Mai Juni Juli Aug. Sept. Okt. Nov. Dez.)

  @ru_months ~w(янв. февр. марта апр. мая июня июля авг. сент. окт. нояб. дек.)

  @fr_months ~w(janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc.)

  @uk_months ~w(січ. лют. берез. квіт. трав. черв. лип. серп. верес. жовт. листоп. груд.)

  @pl_months ~w(sty. lut. mar. kwi. maj cze. lip. sie. wrz. paź. lis. gru.)

  @it_months ~w(gen. feb. mar. apr. mag. giu. lug. ago. set. ott. nov. dic.)

  @es_months ~w(ene. feb. mar. abr. may. jun. jul. ago. sept. oct. nov. dic.)

  @tr_months ~w(Oca Şub Mar Nis May Haz Tem Ağu Eyl Eki Kas Ara)

  @ar_months ~w(يناير فبراير مارس أبريل مايو يونيو يوليو أغسطس سبتمبر أكتوبر نوفمبر ديسمبر)

  @id_months ~w(Jan Feb Mar Apr Mei Jun Jul Agu Sep Okt Nov Des)

  @doc "A short date in the language of the process, for example \"Oct 17\", \"17 de out.\", \"17. Okt.\", \"17 окт.\", \"17 oct.\", \"17 жовт.\", \"17 paź.\", \"17 ott.\", \"17 oct.\", \"10月17日\", \"17 Eki\", \"17 أكتوبر\", \"17 Okt\" or \"10월 17일\"."
  def short_date(date) do
    case Gettext.get_locale(OctomoctoWeb.Gettext) do
      "pt" ->
        Calendar.strftime(date, "%-d de %b",
          abbreviated_month_names: &Enum.at(@pt_months, &1 - 1)
        )

      "de" ->
        Calendar.strftime(date, "%-d. %b", abbreviated_month_names: &Enum.at(@de_months, &1 - 1))

      "ru" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@ru_months, &1 - 1))

      "fr" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@fr_months, &1 - 1))

      "uk" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@uk_months, &1 - 1))

      "pl" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@pl_months, &1 - 1))

      "it" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@it_months, &1 - 1))

      "es" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@es_months, &1 - 1))

      locale when locale in ["ja", "zh"] ->
        Calendar.strftime(date, "%-m月%-d日")

      "tr" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@tr_months, &1 - 1))

      "ar" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@ar_months, &1 - 1))

      "id" ->
        Calendar.strftime(date, "%-d %b", abbreviated_month_names: &Enum.at(@id_months, &1 - 1))

      "ko" ->
        Calendar.strftime(date, "%-m월 %-d일")

      _ ->
        Calendar.strftime(date, "%b %-d")
    end
  end

  # English, then the languages with translations of the game. A page
  # that is not a game, such as the donate page, is `:all`: it has all the
  # languages.
  defp locales(:all), do: ["en" | other_locales()]

  defp locales(game) do
    ["en" | for({locale, games} <- @games, game in games, do: locale)]
  end
end
