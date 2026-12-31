port module Whack exposing (main)

{-| Whack-a-Squid: squids come up from the holes of one shared board for 45
seconds, and the players tap them. A fast tap gives more points (see
`molePoints`). Some of them are bombs. A tap on a bomb takes 3 points, a
tap on an empty hole takes 1 point.

A game is for 1 or 2 players. In a game of 2 players, each squid is for
one of them (its `owner`). This browser shows the squids of its player as
squids (indigo), and the squids of the other player as octopi (orange).
Thus "my" shape and color are the same in all games. A tap on an octopus
takes it down, and gives its points to the other player.

The server owns the game: it brings the squids up and takes them down,
and it counts the points. Each squid has the times of the server when it
comes up (`from`) and goes down (`until`). This module draws them at the
time of the server, as well as this browser knows it (see `offset`, as in
Graze).

A tap shows its result at once, without a wait for the server: the squid
goes down, and its points, "−1" or "−3" float up from the hole ("✗" for a
octopus). The score comes from the server, so a tap on a squid that the
other player whacked a moment before gives no point.

The port names start with "whack", because Elm does not allow two ports
with the same name in one bundle.

-}

import Browser
import Browser.Dom
import Browser.Events
import Dict exposing (Dict)
import Html exposing (Html, a, aside, button, div, h1, img, input, li, ol, p, span, text, ul)
import Html.Attributes exposing (alt, attribute, class, classList, href, id, readonly, rel, src, style, target, value)
import Html.Events exposing (onClick)
import Html.Keyed
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Press
import Process
import Svg exposing (Svg)
import Svg.Attributes as SA
import Task
import Time



-- PORTS


port whackHit : Encode.Value -> Cmd msg


port whackRestart : () -> Cmd msg


{-| Starts the next game for all players, see OctomoctoWeb.NextGame
-}
port whackNextGame : () -> Cmd msg


{-| The game for the result screen, when the game picked it (see
Octomocto.NextPick)
-}
port whackNextGamePick : (NextGame -> msg) -> Sub msg


port whackCopyText : String -> Cmd msg


port whackJoined : (Decode.Value -> msg) -> Sub msg


port whackState : (Decode.Value -> msg) -> Sub msg


port whackJoinFailed : (String -> msg) -> Sub msg


port whackWatchers : (Int -> msg) -> Sub msg


port whackPlaySound : String -> Cmd msg


port whackSaveMuted : Bool -> Cmd msg



-- MODEL


{-| The `name` is the display name of a signed-in player, or Nothing for a
guest. Then the player is known by the `colorName`.
-}
type alias Player =
    { id : String
    , name : Maybe String
    , colorName : String
    , score : Int
    }


type Kind
    = Squid
    | Bomb


{-| A squid (or a bomb) is up in the `hole` from the time `from` until
the time `until` of the server, or until a player whacks it (`hitBy`).
Then the `points` are the points that the whack gave: to the `owner` for an
squid, and to the `hitBy` player (below zero) for a bomb. A bomb has no
`owner`.
-}
type alias Mole =
    { id : Int
    , hole : Int
    , kind : Kind
    , owner : Maybe String
    , from : Float
    , until : Float
    , hitBy : Maybe String
    , points : Maybe Int
    }


type alias Counts =
    { id : String
    , hits : Int
    , misses : Int
    , bombs : Int

    -- The squids of the other player that the player whacked
    , gifts : Int
    }


type alias Game =
    { players : List Player

    -- The players at the end of the field. They stay here when they leave
    -- the game. Nothing before the end.
    , finalPlayers : Maybe (List Player)
    , moles : List Mole
    , counts : List Counts

    -- The time of the server when it sent the state
    , now : Float

    -- The time since the field started. After the end, the final time.
    , elapsedMs : Int
    , waiting : Bool
    , finished : Bool
    , playersNeeded : Int
    , durationMs : Int
    , holes : Int

    -- How long after `until` the server still accepts a whack
    , lagMs : Float

    -- The time of the pop-up animation of a squid. The time for the
    -- points counts from its end.
    , popupMs : Float
    }


{-| The player id of this browser. Nothing for a watcher.
-}
type alias Me =
    Maybe String


type Connection
    = Connecting
    | Joined Me Game
    | Failed String


type alias NextGame =
    { name : String
    , path : String

    -- The image of the game, as a `data:` URL
    , icon : String

    -- True when the game is new for the player: the result says "Or try".
    -- If not, it says "Or play".
    , isNew : Bool
    }


{-| A text that floats up from a hole after a tap of this player, such as
"+1". The `at` is the local time of the tap.
-}
type alias Popup =
    { id : Int
    , hole : Int
    , label : String
    , good : Bool
    , at : Float
    }


{-| The texts in the language of the page, by the English text (see
`OctomoctoWeb.WhackHTML.elm_texts/0`). The `plurals` have each plural form
of the `locale` (see `OctomoctoWeb.WhackHTML.elm_plurals/0`).
-}
type alias Texts =
    { strings : Dict String String
    , plurals : Dict String (List String)
    , locale : String
    }


type alias Model =
    { gameUrl : String
    , settingsUrl : String
    , nextGame : NextGame

    -- The page to support the author, in the language of the page
    , donateUrl : String
    , texts : Texts
    , guest : Bool
    , connection : Connection
    , copied : Bool

    -- The time of the server minus the local time, in milliseconds, see
    -- Graze.elm
    , offset : Maybe Float

    -- The local time (in ms) when the field started, and the local time
    -- of the last frame
    , clockStart : Float
    , now : Float

    -- True from the end of a game until the result screen shows. During
    -- this time, the board fades under the "Time's up!" text and has no
    -- controls. A player taps quickly during the game, and a late tap
    -- must not hit a control of the result screen.
    , ending : Bool

    -- The squids that this player whacked in this browser: the id and the
    -- local time. They go down at once.
    , tapped : Dict Int Float
    , popups : List Popup
    , nextPopup : Int
    , beepedStep : Maybe Int
    , muted : Bool
    , watchers : Int
    , viewport : ( Float, Float )
    }


type alias Flags =
    { gameUrl : String
    , settingsUrl : String
    , nextGame : NextGame
    , donateUrl : String
    , guest : Bool
    , muted : Bool
    , texts : Decode.Value
    , plurals : Decode.Value
    , locale : String
    }


init : Flags -> ( Model, Cmd Msg )
init flags =
    ( { gameUrl = flags.gameUrl
      , settingsUrl = flags.settingsUrl
      , nextGame = flags.nextGame
      , donateUrl = flags.donateUrl
      , texts =
            { strings = Decode.decodeValue (Decode.dict Decode.string) flags.texts |> Result.withDefault Dict.empty
            , plurals = Decode.decodeValue (Decode.dict (Decode.list Decode.string)) flags.plurals |> Result.withDefault Dict.empty
            , locale = flags.locale
            }
      , guest = flags.guest
      , connection = Connecting
      , copied = False
      , offset = Nothing
      , clockStart = 0
      , now = 0
      , ending = False
      , tapped = Dict.empty
      , popups = []
      , nextPopup = 0
      , beepedStep = Nothing
      , muted = flags.muted
      , watchers = 0
      , viewport = ( 1024, 768 )
      }
    , Task.perform (\vp -> Resized vp.viewport.width vp.viewport.height) Browser.Dom.getViewport
    )


popupMs : Float
popupMs =
    700


{-| The time from the end of a game to the result screen.
-}
endingMs : Float
endingMs =
    2500



-- UPDATE


type Msg
    = GotJoined Decode.Value
    | GotNextGame NextGame
    | GotState Decode.Value
    | Received Me Game Time.Posix
    | GotJoinFailed String
    | GotWatchers Int
    | Whack Int
    | Frame Time.Posix
    | ShowResult
    | Restart
    | StartNextGame
    | CopyLink
    | CopiedTimeout
    | ToggleMuted
    | Resized Float Float


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        GotNextGame picked ->
            ( { model | nextGame = picked }, Cmd.none )

        GotJoined value ->
            case Decode.decodeValue joinedDecoder value of
                Ok ( me, game ) ->
                    ( model, Task.perform (Received me game) Time.now )

                Err err ->
                    ( { model | connection = Failed (Decode.errorToString err) }, Cmd.none )

        GotState value ->
            case ( model.connection, Decode.decodeValue gameDecoder value ) of
                ( Joined me _, Ok game ) ->
                    ( model, Task.perform (Received me game) Time.now )

                _ ->
                    ( model, Cmd.none )

        Received me game time ->
            let
                local =
                    toFloat (Time.posixToMillis time)

                candidate =
                    game.now - local

                -- The clocks can drift, so an old difference goes down
                -- slowly
                offset =
                    case model.offset of
                        Just old ->
                            max candidate (old - 0.1)

                        Nothing ->
                            candidate

                previous =
                    case model.connection of
                        Joined _ old ->
                            Just old

                        _ ->
                            Nothing

                -- The game ended in front of this browser. A page that
                -- opens on a finished game shows the result at once.
                justFinished =
                    case previous of
                        Just old ->
                            not old.finished && game.finished

                        Nothing ->
                            False

                -- The final state from the server has no squids. The last
                -- squids stay on the board, to fade away with it.
                shown =
                    case ( justFinished, previous ) of
                        ( True, Just old ) ->
                            { game | moles = old.moles }

                        _ ->
                            game

                moleIds =
                    List.map .id shown.moles

                sounds =
                    case model.connection of
                        Joined _ old ->
                            stateSounds me old game

                        _ ->
                            []

                newField =
                    case model.connection of
                        Joined _ old ->
                            old.finished && not game.finished || not old.waiting && game.waiting

                        _ ->
                            False

                -- The other player whacked these squids of this player,
                -- so this player got their points
                gifts =
                    case model.connection of
                        Joined _ old ->
                            List.filter
                                (\m ->
                                    (m.kind == Squid)
                                        && (m.owner /= Nothing && m.owner == me)
                                        && (m.hitBy /= Nothing && m.hitBy /= me)
                                        && not (Dict.member m.id model.tapped)
                                        && not (List.any (\o -> o.id == m.id && o.hitBy /= Nothing) old.moles)
                                )
                                game.moles

                        _ ->
                            []

                giftPopups =
                    List.indexedMap
                        (\index m ->
                            { id = model.nextPopup + index
                            , hole = m.hole
                            , label = "+" ++ String.fromInt (Maybe.withDefault 0 m.points)
                            , good = True
                            , at = local
                            }
                        )
                        gifts

                received =
                    { model
                        | connection = Joined me shown
                        , offset = Just offset
                        , clockStart = local - toFloat game.elapsedMs
                        , now = local
                        , ending = justFinished || model.ending && not newField
                        , tapped = Dict.filter (\id _ -> List.member id moleIds) model.tapped
                        , popups =
                            if newField then
                                []

                            else
                                model.popups ++ giftPopups
                        , nextPopup = model.nextPopup + List.length giftPopups
                    }
            in
            beepCountdown received
                |> Tuple.mapSecond
                    (\cmd ->
                        Cmd.batch
                            [ cmd
                            , playSounds model sounds
                            , if justFinished then
                                Process.sleep endingMs |> Task.perform (\_ -> ShowResult)

                              else
                                Cmd.none
                            ]
                    )

        GotJoinFailed reason ->
            ( { model | connection = Failed reason }, Cmd.none )

        GotWatchers count ->
            ( { model | watchers = count }, Cmd.none )

        Whack hole ->
            case model.connection of
                Joined ((Just _) as me) game ->
                    if running model game then
                        whack model me game hole

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Frame time ->
            let
                local =
                    toFloat (Time.posixToMillis time)
            in
            beepCountdown
                { model
                    | now = local
                    , popups = List.filter (\popup -> local - popup.at < popupMs) model.popups
                }

        ShowResult ->
            case model.connection of
                Joined me game ->
                    -- A new game can start before this message comes
                    if model.ending && game.finished then
                        ( { model | ending = False }, playSounds model (endSounds me game) )

                    else
                        ( model, Cmd.none )

                _ ->
                    ( model, Cmd.none )

        Restart ->
            ( model, whackRestart () )

        StartNextGame ->
            ( model, whackNextGame () )

        CopyLink ->
            ( { model | copied = True }
            , Cmd.batch
                [ whackCopyText model.gameUrl
                , Process.sleep 1500 |> Task.perform (\_ -> CopiedTimeout)
                ]
            )

        CopiedTimeout ->
            ( { model | copied = False }, Cmd.none )

        Resized width height ->
            ( { model | viewport = ( width, height ) }, Cmd.none )

        ToggleMuted ->
            ( { model | muted = not model.muted }, whackSaveMuted (not model.muted) )


{-| A tap of this player on the hole. The result shows at once, and the tap
goes to the server.
-}
whack : Model -> Me -> Game -> Int -> ( Model, Cmd Msg )
whack model me game hole =
    let
        at =
            serverNow model

        target =
            game.moles
                |> List.filter (\mole -> mole.hole == hole && tappable model game mole)
                |> List.head

        ( label, good, sound ) =
            case target of
                Just mole ->
                    case mole.kind of
                        Bomb ->
                            ( "−3", False, "boom" )

                        Squid ->
                            if mine me game mole then
                                ( "+" ++ String.fromInt (molePoints game mole at), True, "hit" )

                            else
                                ( "✗", False, "miss" )

                Nothing ->
                    ( "−1", False, "miss" )

        popup =
            { id = model.nextPopup, hole = hole, label = label, good = good, at = model.now }

        tapped =
            case target of
                Just mole ->
                    Dict.insert mole.id model.now model.tapped

                Nothing ->
                    model.tapped
    in
    ( { model | tapped = tapped, popups = model.popups ++ [ popup ], nextPopup = model.nextPopup + 1 }
    , Cmd.batch
        [ whackHit (Encode.object [ ( "hole", Encode.int hole ), ( "at", Encode.float at ) ])
        , playSounds model [ sound ]
        ]
    )


{-| True in a game of 2 players.
-}
versus : Game -> Bool
versus game =
    game.playersNeeded > 1


{-| The player whose squids this browser shows as squids: this player, or
the first player for a watcher.
-}
home : Me -> Game -> Maybe String
home me game =
    case me of
        Just _ ->
            me

        Nothing ->
            List.head game.players |> Maybe.map .id


{-| True for a squid that this browser shows as a squid, and that its
player must tap. The squid of a player who left the game is for all
players.
-}
mine : Me -> Game -> Mole -> Bool
mine me game mole =
    case mole.owner of
        Just owner ->
            not (versus game)
                || (Just owner == home me game)
                || not (List.any (\player -> player.id == owner) game.players)

        Nothing ->
            True


{-| The points of a squid for a tap at the time `at` of the server. The
time counts from the end of the pop-up animation: 3 points in the first
third of the lifetime after it, 2 points in the second third, and 1 point
later. The server calculates the same, see Octomocto.Whack.Game.
-}
molePoints : Game -> Mole -> Float -> Int
molePoints game mole at =
    let
        third =
            (mole.until - mole.from) / 3

        counted =
            at - mole.from - game.popupMs
    in
    if counted < third then
        3

    else if counted < 2 * third then
        2

    else
        1


{-| A squid that this player can whack now: nobody whacked it, and it is
up, or it went down a moment ago (the server accepts that, see `lagMs`).
-}
tappable : Model -> Game -> Mole -> Bool
tappable model game mole =
    let
        t =
            serverNow model
    in
    mole.hitBy
        == Nothing
        && not (Dict.member mole.id model.tapped)
        && (t <= mole.until + game.lagMs / 2)


{-| True while the field runs: after the countdown and before the end.
-}
running : Model -> Game -> Bool
running model game =
    not game.waiting && not game.finished && model.now >= model.clockStart


serverNow : Model -> Float
serverNow model =
    model.now + Maybe.withDefault 0 model.offset


{-| The seconds left in the countdown (3, 2, 1), 0 after it, and Nothing
when no field runs.
-}
countdownStep : Model -> Maybe Int
countdownStep model =
    case model.connection of
        Joined _ game ->
            if game.waiting || game.finished then
                Nothing

            else
                Just (max 0 (ceiling ((model.clockStart - model.now) / 1000)))

        _ ->
            Nothing


beepCountdown : Model -> ( Model, Cmd Msg )
beepCountdown model =
    let
        step =
            countdownStep model

        sounds =
            if step == model.beepedStep then
                []

            else
                case step of
                    Just 0 ->
                        if Maybe.withDefault 0 model.beepedStep > 0 then
                            [ "go" ]

                        else
                            []

                    Just _ ->
                        [ "countdown" ]

                    Nothing ->
                        []
    in
    ( { model | beepedStep = step }, playSounds model sounds )


playSounds : Model -> List String -> Cmd Msg
playSounds model names =
    if model.muted then
        Cmd.none

    else
        Cmd.batch (List.map whackPlaySound names)


{-| The sounds for the change from the old state to the new one: the start
of a game with more players, a squid that another player whacked, and
the end. The sounds of my own taps play at the tap, and the sound of the
end plays with the result screen (see `endSounds`).
-}
stateSounds : Me -> Game -> Game -> List String
stateSounds me old new =
    let
        startSound =
            if old.waiting && not new.waiting && List.length new.players > 1 then
                [ "start" ]

            else
                []

        hitBefore id =
            List.any (\m -> m.id == id && m.hitBy /= Nothing) old.moles

        otherHit =
            if
                List.any
                    (\m -> m.hitBy /= Nothing && m.hitBy /= me && m.kind == Squid && not (hitBefore m.id))
                    new.moles
            then
                [ "other_hit" ]

            else
                []
    in
    startSound ++ otherHit


{-| The sound of the result for a player. It plays when the result screen
shows, so that it does not give the result during the "Time's up!" text.
-}
endSounds : Me -> Game -> List String
endSounds me game =
    if me == Nothing then
        []

    else
        let
            players =
                resultPlayers game
        in
        case ( List.length players, winners players ) of
            ( 1, _ ) ->
                [ "win" ]

            ( _, [ winner ] ) ->
                if Just winner.id == me then
                    [ "win" ]

                else
                    [ "lose" ]

            _ ->
                [ "lose" ]


{-| The players of the result, also when some of them left the game after
the end
-}
resultPlayers : Game -> List Player
resultPlayers game =
    Maybe.withDefault game.players game.finalPlayers


winners : List Player -> List Player
winners players =
    let
        best =
            List.maximum (List.map .score players) |> Maybe.withDefault 0
    in
    List.filter (\p -> p.score == best) players



-- DECODERS


joinedDecoder : Decoder ( Me, Game )
joinedDecoder =
    Decode.map2 Tuple.pair
        (Decode.field "player_id" (Decode.nullable Decode.string))
        (Decode.field "state" gameDecoder)


gameDecoder : Decoder Game
gameDecoder =
    Decode.succeed Game
        |> andMap (Decode.field "players" (Decode.list playerDecoder))
        |> andMap (Decode.maybe (Decode.field "final_players" (Decode.list playerDecoder)))
        |> andMap (Decode.field "moles" (Decode.list moleDecoder))
        |> andMap (Decode.field "counts" (Decode.list countsDecoder))
        |> andMap (Decode.field "now" Decode.float)
        |> andMap (Decode.field "elapsed_ms" Decode.int)
        |> andMap (Decode.field "waiting" Decode.bool)
        |> andMap (Decode.field "finished" Decode.bool)
        |> andMap (Decode.field "players_needed" Decode.int)
        |> andMap (Decode.field "duration_ms" Decode.int)
        |> andMap (Decode.field "holes" Decode.int)
        |> andMap (Decode.field "lag_ms" Decode.float)
        |> andMap (Decode.oneOf [ Decode.field "popup_ms" Decode.float, Decode.succeed 120 ])


andMap : Decoder a -> Decoder (a -> b) -> Decoder b
andMap =
    Decode.map2 (|>)


playerDecoder : Decoder Player
playerDecoder =
    Decode.map4 Player
        (Decode.field "id" Decode.string)
        (Decode.field "name" (Decode.nullable Decode.string))
        (Decode.field "color_name" Decode.string)
        (Decode.field "score" Decode.int)


moleDecoder : Decoder Mole
moleDecoder =
    Decode.map8 Mole
        (Decode.field "id" Decode.int)
        (Decode.field "hole" Decode.int)
        (Decode.field "kind" Decode.string
            |> Decode.map
                (\kind ->
                    if kind == "bomb" then
                        Bomb

                    else
                        Squid
                )
        )
        (Decode.maybe (Decode.field "owner" Decode.string))
        (Decode.field "from" Decode.float)
        (Decode.field "until" Decode.float)
        (Decode.field "hit_by" (Decode.nullable Decode.string))
        (Decode.maybe (Decode.field "points" Decode.int))


countsDecoder : Decoder Counts
countsDecoder =
    Decode.map5 Counts
        (Decode.field "id" Decode.string)
        (Decode.field "hits" Decode.int)
        (Decode.field "misses" Decode.int)
        (Decode.field "bombs" Decode.int)
        (Decode.oneOf [ Decode.field "gifts" Decode.int, Decode.succeed 0 ])



-- SUBSCRIPTIONS


subscriptions : Model -> Sub Msg
subscriptions model =
    Sub.batch
        [ whackJoined GotJoined
        , whackNextGamePick GotNextGame
        , whackState GotState
        , whackJoinFailed GotJoinFailed
        , whackWatchers GotWatchers
        , Browser.Events.onResize (\w h -> Resized (toFloat w) (toFloat h))
        , case model.connection of
            Joined _ game ->
                if not game.waiting && not game.finished || model.popups /= [] then
                    Browser.Events.onAnimationFrame Frame

                else
                    Sub.none

            _ ->
                Sub.none
        ]



-- VIEW


{-| The text in the language of the page. A text without a translation
stays in English.
-}
tr : Texts -> String -> String
tr texts english =
    Dict.get english texts.strings |> Maybe.withDefault english


{-| The text in the language of the page, with the values in its `{name}`
parts.
-}
tf : Texts -> String -> List ( String, String ) -> String
tf texts english values =
    List.foldl (\( name, value ) result -> String.replace ("{" ++ name ++ "}") value result) (tr texts english) values


{-| The text with the number in the plural form of the language. Without
the forms, the text is in English. A negative number has the form of the
same number above zero.
-}
plural : Texts -> String -> Int -> String
plural texts english n =
    Dict.get english texts.plurals
        |> Maybe.andThen (List.drop (pluralForm texts.locale (abs n)) >> List.head)
        |> Maybe.withDefault english
        |> String.replace "{count}" (String.fromInt n)


{-| The index of the plural form of the number in the language. The rules
are the same as in `Gettext.Plural` on the server.
-}
pluralForm : String -> Int -> Int
pluralForm locale n =
    let
        ones =
            modBy 10 n

        hundreds =
            modBy 100 n

        few =
            ones >= 2 && ones <= 4 && (hundreds < 10 || hundreds >= 20)
    in
    case locale of
        "ru" ->
            slavicForm (ones == 1 && hundreds /= 11) few

        "uk" ->
            slavicForm (ones == 1 && hundreds /= 11) few

        "pl" ->
            slavicForm (n == 1) few

        "ar" ->
            if n <= 2 then
                n

            else if hundreds >= 3 && hundreds <= 10 then
                3

            else if hundreds >= 11 then
                4

            else
                5

        "fr" ->
            boolToInt (n > 1)

        "tr" ->
            boolToInt (n > 1)

        "ja" ->
            0

        "zh" ->
            0

        "id" ->
            0

        "ko" ->
            0

        _ ->
            boolToInt (n /= 1)


{-| The form for one, for a few, or for many
-}
slavicForm : Bool -> Bool -> Int
slavicForm one few =
    if one then
        0

    else if few then
        1

    else
        2


boolToInt : Bool -> Int
boolToInt value =
    if value then
        1

    else
        0


{-| The text in the language of the page, with the link in its `{name}`
part
-}
withLink : Texts -> String -> String -> Html msg -> List (Html msg)
withLink texts english name link =
    case String.split ("{" ++ name ++ "}") (tr texts english) of
        [ before, after ] ->
            [ text before, link, text after ]

        _ ->
            [ text (tr texts english), link ]


view : Model -> Html Msg
view model =
    case model.connection of
        Connecting ->
            p [ id "whack-connecting", class "py-24 text-center opacity-60" ] [ text (tr model.texts "Joining the game…") ]

        Failed reason ->
            p [ id "whack-failed", class "py-24 text-center text-red-600 dark:text-red-400" ] [ text (tf model.texts "Could not join the game: {reason}" [ ( "reason", reason ) ]) ]

        Joined me game ->
            viewGame model me game


viewGame : Model -> Me -> Game -> Html Msg
viewGame model me game =
    div
        [ id "whack-root"
        , class "flex w-full flex-col gap-2 select-none max-lg:landscape:flex-row max-lg:landscape:items-start max-lg:landscape:gap-3 lg:flex-row lg:items-start lg:gap-8"
        , classList [ ( "is-playing", not game.waiting && not game.finished ) ]
        ]
        [ aside [ id "whack-panel", class "flex flex-col gap-2 max-lg:landscape:w-48 max-lg:landscape:shrink-0 max-lg:landscape:gap-4 lg:sticky lg:top-6 lg:w-72 lg:shrink-0 lg:gap-5" ]
            [ div [ class "flex items-center gap-1 max-lg:landscape:flex-col max-lg:landscape:items-start max-lg:landscape:gap-4 lg:contents" ]
                [ div [ class "min-w-0 lg:order-1" ]
                    [ div [ class "flex items-center gap-1 lg:gap-2" ]
                        [ a [ id "whack-home", href "/", class "me-1 shrink-0 transition lg:me-0" ]
                            [ img [ src "/images/mark.svg", alt "octomocto", class "h-8 w-auto dark:hidden lg:h-9" ] []
                            , img [ src "/images/mark-on-dark.svg", alt "octomocto", class "hidden h-8 w-auto dark:block lg:h-9" ] []
                            ]
                        , h1 [ class "truncate text-xl font-semibold tracking-tight lg:text-2xl" ]
                            [ a [ id "whack-title-link", href model.settingsUrl, class "transition hover:text-octo-indigo dark:hover:text-octo-indigo-light" ] [ text (tr model.texts "Whack-a-Squid") ] ]
                        , viewWatchers model.texts (me == Nothing) model.watchers
                        ]
                    , p [ class "hidden text-sm opacity-60 lg:block" ]
                        [ text
                            (tr model.texts
                                (if versus game && me /= Nothing then
                                    "Tap your squids, but not the octopi or the bombs."

                                 else
                                    "Tap the squids, but not the bombs."
                                )
                            )
                        ]
                    ]
                , viewClock model me game
                , viewMenu model.texts model.muted (me /= Nothing)
                ]
            , if game.playersNeeded > 1 then
                viewShareLink model

              else
                text ""
            , if game.playersNeeded > 1 then
                viewScores model.texts me game

              else
                text ""
            ]
        , div [ class "min-w-0 flex-1" ] [ viewBoard model me game ]
        ]


viewBoard : Model -> Me -> Game -> Html Msg
viewBoard model me game =
    div
        [ id "whack-board"
        , class "whack-board relative mx-auto rounded-2xl p-2 shadow-sm ring-1 sm:p-4"
        , style "width" (fieldWidth model me game)
        ]
        [ div
            [ id "whack-holes"
            , class "whack-holes grid grid-cols-4 gap-1 max-lg:portrait:grid-cols-3 sm:gap-3"
            , classList [ ( "is-ended", game.finished ) ]
            , style "animation-duration" (String.fromFloat endingMs ++ "ms")
            ]
            (List.map (viewHole model me game) (List.range 0 (game.holes - 1)))
        , if game.waiting then
            viewWaiting model.texts game

          else if Maybe.withDefault 0 (countdownStep model) > 0 then
            viewCountdown (Maybe.withDefault 0 (countdownStep model))

          else if game.finished && model.ending then
            viewTimeUp model.texts

          else if game.finished then
            viewResult model me game

          else
            text ""
        ]


{-| A hole with the squids in it. Only the part of a squid above the
middle of the hole shows, so it comes up from the hole and goes down into
it (see the CSS).
-}
viewHole : Model -> Me -> Game -> Int -> Html Msg
viewHole model me game hole =
    let
        moles =
            List.filter (\mole -> mole.hole == hole) game.moles

        popups =
            List.filter (\popup -> popup.hole == hole) model.popups
    in
    button
        [ id ("whack-hole-" ++ String.fromInt hole)
        -- The `after:` box fills half of the gap of the grid on each side,
        -- so a tap between two holes goes to the nearer hole
        , class "whack-hole relative aspect-square touch-none after:absolute after:-inset-0.5 sm:after:-inset-1.5"
        , classList [ ( "is-clickable", me /= Nothing && running model game ) ]
        , attribute "aria-label" (tf model.texts "Hole {number}" [ ( "number", String.fromInt (hole + 1) ) ])
        , Press.onPress (Whack hole)
        , Press.onKeyClick (Whack hole)
        ]
        [ div [ class "whack-dirt absolute inset-x-[10%] bottom-[14%] h-[24%] rounded-[50%]" ] []
        , Html.Keyed.node "div"
            [ class "pointer-events-none absolute inset-x-0 top-0 bottom-[26%] overflow-hidden" ]
            (List.map (\mole -> ( String.fromInt mole.id, viewMole model me game mole )) moles)
        , Html.Keyed.node "div"
            [ class "pointer-events-none absolute inset-0" ]
            (List.map
                (\popup ->
                    ( String.fromInt popup.id
                    , span
                        [ class "whack-popup absolute inset-x-0 top-[18%] text-center text-2xl font-bold sm:text-4xl"
                        , classList [ ( "is-good", popup.good ), ( "is-bad", not popup.good ) ]
                        ]
                        [ text popup.label ]
                    )
                )
                popups
            )
        ]


viewMole : Model -> Me -> Game -> Mole -> Html Msg
viewMole model me game mole =
    let
        byMe =
            Dict.member mole.id model.tapped || (mole.hitBy /= Nothing && mole.hitBy == me)

        hit =
            byMe || mole.hitBy /= Nothing

        down =
            serverNow model > mole.until
    in
    div
        [ class "whack-mole absolute inset-x-[16%] bottom-0 h-[76%]"
        , classList
            [ ( "is-hit", hit )
            , ( "is-hit-other", hit && not byMe )
            , ( "is-down", down && not hit )
            ]
        ]
        [ case mole.kind of
            Squid ->
                if mine me game mole then
                    squidSvg

                else
                    octopusSvg

            Bomb ->
                bombSvg
        ]


{-| The squid of the other player, an octopus: the octopus of the site mark,
with a round head and two arms on each side.
The arms go out of the 100 x 100 box, so the SVG shows its overflow. In a
hole, the box of the hole clips them.
-}
octopusSvg : Html Msg
octopusSvg =
    Svg.svg [ SA.viewBox "0 0 100 100", SA.class "size-full overflow-visible" ]
        [ Svg.g [ SA.transform "translate(50 72) scale(0.62) translate(-120 -88)" ]
            [ Svg.g [ SA.class "whack-octopus-arms", SA.fill "none", SA.strokeWidth "18", SA.strokeLinecap "round" ]
                [ Svg.path [ SA.d "M78 120C52 128 34 112 30 86" ] []
                , Svg.path [ SA.d "M92 134C64 142 30 140 10 118" ] []
                , Svg.path [ SA.d "M162 120C188 128 206 112 210 86" ] []
                , Svg.path [ SA.d "M148 134C176 142 210 140 230 118" ] []
                ]
            , Svg.circle [ SA.class "whack-octopus", SA.cx "120", SA.cy "88", SA.r "62" ] []
            , Svg.circle [ SA.cx "98", SA.cy "84", SA.r "15", SA.fill "#ffffff" ] []
            , Svg.circle [ SA.cx "142", SA.cy "84", SA.r "15", SA.fill "#ffffff" ] []
            , Svg.circle [ SA.cx "98", SA.cy "90", SA.r "7", SA.fill "#171532" ] []
            , Svg.circle [ SA.cx "142", SA.cy "90", SA.r "7", SA.fill "#171532" ] []
            , Svg.path [ SA.d "M110 112Q120 120 130 112", SA.fill "none", SA.stroke "#171532", SA.strokeWidth "5", SA.strokeLinecap "round" ] []
            ]
        ]


{-| The squid of this player. Its head is pointed, with two round fins, so
that its shape is different from the round octopus and from the round
bomb as soon as its top comes out of the hole. Thus a player who
cannot tell the colors apart can play. Its arms are thin and come out of
the hole. They go out of the 100 x 100 box, as the arms of the octopus.
-}
squidSvg : Html Msg
squidSvg =
    Svg.svg [ SA.viewBox "0 0 100 100", SA.class "size-full overflow-visible" ]
        [ Svg.g [ SA.class "whack-squid-arms", SA.fill "none", SA.strokeWidth "7", SA.strokeLinecap "round" ]
            [ Svg.path [ SA.d "M31 102 C18 102 8 94 6 80" ] []
            , Svg.path [ SA.d "M28 106 C12 108 -4 100 -12 88" ] []
            , Svg.path [ SA.d "M69 102 C82 102 92 94 94 80" ] []
            , Svg.path [ SA.d "M72 106 C88 108 104 100 112 88" ] []
            ]
        , Svg.path
            [ SA.class "whack-squid"
            , SA.d "M50 2 C60 8 74 16 84 28 C92 38 88 48 78 46 C76 46 75 45 74 44 C78 60 77 84 73 104 H27 C23 84 22 60 26 44 C25 45 24 46 22 46 C12 48 8 38 16 28 C26 16 40 8 50 2 Z"
            ]
            []
        , Svg.circle [ SA.cx "39", SA.cy "64", SA.r "9.5", SA.fill "#ffffff" ] []
        , Svg.circle [ SA.cx "61", SA.cy "64", SA.r "9.5", SA.fill "#ffffff" ] []
        , Svg.circle [ SA.cx "39", SA.cy "67.8", SA.r "4.5", SA.fill "#171532" ] []
        , Svg.circle [ SA.cx "61", SA.cy "67.8", SA.r "4.5", SA.fill "#171532" ] []
        , Svg.path [ SA.d "M44 82 Q50 87 56 82", SA.fill "none", SA.stroke "#171532", SA.strokeWidth "3.2", SA.strokeLinecap "round" ] []
        ]


bombSvg : Html Msg
bombSvg =
    Svg.svg [ SA.viewBox "0 0 100 100", SA.class "size-full" ]
        [ Svg.path [ SA.d "M62 30 q6 -14 18 -16", SA.fill "none", SA.stroke "#92400e", SA.strokeWidth "4", SA.strokeLinecap "round" ] []
        , Svg.circle [ SA.class "whack-spark", SA.cx "81", SA.cy "13", SA.r "6", SA.fill "#f97316" ] []
        , Svg.rect [ SA.x "52", SA.y "26", SA.width "16", SA.height "12", SA.rx "3", SA.fill "#374151", SA.transform "rotate(30 60 32)" ] []
        , Svg.circle [ SA.cx "50", SA.cy "64", SA.r "34", SA.fill "#1f2933" ] []
        , Svg.ellipse [ SA.cx "38", SA.cy "50", SA.rx "8", SA.ry "5", SA.fill "#ffffff", SA.opacity "0.35", SA.transform "rotate(-35 38 50)" ] []
        ]


largeScreen : Float
largeScreen =
    1024


{-| The height in pixels of the screen that is not for the board, as in
Graze.
-}
reservedHeight : Model -> Me -> Game -> Float
reservedHeight model me game =
    let
        ( width, height ) =
            model.viewport
    in
    if width >= largeScreen then
        48

    else if width > height then
        16

    else
        16
            + 48
            + (if game.playersNeeded > 1 then
                46 + 36

               else
                0
              )
            + (if me == Nothing then
                52

               else
                0
              )


{-| True when the board is 3 holes wide and 4 holes high: on a small screen
in portrait, such as a phone. On the other screens, the board is 4 holes
wide and 3 holes high. The classes of the grid (see `viewBoard`) have the
same rule.
-}
vertical : Model -> Bool
vertical model =
    let
        ( width, height ) =
            model.viewport
    in
    width < largeScreen && height >= width


{-| Make the board as wide as possible, but small enough that it is all on
the screen. Its height comes from its width, by the number of its rows and
columns.
-}
fieldWidth : Model -> Me -> Game -> String
fieldWidth model me game =
    let
        ( maxWidth, ratio ) =
            if vertical model then
                ( "30rem", "3 / 4" )

            else
                ( "53rem", "4 / 3" )
    in
    "min(100%, "
        ++ maxWidth
        ++ ", calc((100dvh - "
        ++ String.fromFloat (reservedHeight model me game)
        ++ "px) * "
        ++ ratio
        ++ "))"


viewWatchers : Texts -> Bool -> Int -> Html Msg
viewWatchers texts watching count =
    if watching || count > 0 then
        span
            [ id "whack-watchers"
            , class "flex shrink-0 items-center gap-1 text-sm tabular-nums transition-colors"
            , classList
                [ ( "text-slate-500 dark:text-slate-400", not watching )
                , ( "font-medium text-octo-indigo dark:text-octo-indigo-light", watching )
                ]
            , Html.Attributes.title
                (if watching then
                    tr texts "You are watching this game."

                 else
                    tf texts "Watchers: {count}" [ ( "count", String.fromInt count ) ]
                )
            ]
            [ span [ class "hero-eye size-4" ] [], text (String.fromInt (max count 1)) ]

    else
        text ""


viewMenu : Texts -> Bool -> Bool -> Html Msg
viewMenu texts muted player =
    Html.node "octo-game-menu"
        [ class "relative shrink-0 lg:order-5 lg:self-start"
        , attribute "menu-label" (tr texts "Menu")
        , attribute "restart-label" (tr texts "Restart game")
        , attribute "sound-on-label" (tr texts "Turn the sounds on")
        , attribute "sound-off-label" (tr texts "Turn the sounds off")
        , attribute "locked" "false"
        , attribute "muted" (boolAttribute muted)
        , attribute "player" (boolAttribute player)
        , Html.Events.on "octo-restart" (Decode.succeed Restart)
        , Html.Events.on "octo-toggle-mute" (Decode.succeed ToggleMuted)
        ]
        []


viewShareLink : Model -> Html Msg
viewShareLink model =
    div [ class "flex items-center gap-2 rounded-full bg-octo-mist p-1 ps-4 text-sm lg:order-3 ring-1 ring-octo-indigo/20 max-lg:landscape:flex-col max-lg:landscape:items-stretch max-lg:landscape:rounded-2xl max-lg:landscape:p-2 lg:flex-col lg:items-stretch lg:rounded-2xl lg:p-2 lg:ps-2 dark:bg-octo-indigo/15 dark:ring-octo-indigo-light/25" ]
        [ input
            [ id "whack-link"
            , readonly True
            , value model.gameUrl
            , class "min-w-0 flex-1 truncate bg-transparent text-octo-navy outline-none max-lg:landscape:px-2 max-lg:landscape:py-1 lg:px-2 lg:py-1 dark:text-slate-100"
            ]
            []
        , button
            [ id "whack-copy-link"
            , class "rounded-full bg-octo-indigo px-4 py-1.5 font-medium text-white transition hover:bg-octo-indigo/90 active:scale-95"
            , onClick CopyLink
            ]
            [ text
                (tr model.texts
                    (if model.copied then
                        "Copied!"

                     else
                        "Copy link"
                    )
                )
            ]
        ]


{-| The scores of the players. The row of this player (the first player
for a watcher) is always first, so the squid row is first on all screens.
-}
viewScores : Texts -> Me -> Game -> Html Msg
viewScores texts me game =
    let
        ( own, others ) =
            List.partition (\player -> Just player.id == home me game) game.players
    in
    ul [ id "whack-scores", class "flex flex-wrap gap-2 max-lg:landscape:flex-col lg:order-4 lg:flex-col" ]
        (List.map
            (\player ->
                li
                    [ id ("whack-score-" ++ player.id)
                    , class "flex items-center gap-2 rounded-full bg-white px-3 py-1 text-sm text-slate-800 shadow-sm ring-1 ring-slate-200 dark:bg-white/5 dark:text-slate-100 dark:shadow-none dark:ring-white/10"
                    , classList [ ( "ring-2 ring-octo-indigo dark:ring-octo-indigo-light", Just player.id == me ) ]
                    ]
                    [ span [ class "size-5 shrink-0" ]
                        [ if Just player.id == home me game then
                            squidSvg

                          else
                            octopusSvg
                        ]
                    , span [ class "max-lg:landscape:flex-1 lg:flex-1" ] [ text (playerName texts me player) ]
                    , span [ class "font-semibold tabular-nums" ] [ text (String.fromInt player.score) ]
                    ]
            )
            (own ++ others)
        )


{-| A guest has the name of its color, in the language of the page
-}
playerName : Texts -> Me -> Player -> String
playerName texts me player =
    let
        name =
            Maybe.withDefault (tr texts player.colorName) player.name
    in
    if Just player.id == me then
        tf texts "{name} (you)" [ ( "name", name ) ]

    else
        name


{-| The time left on the left, and the score of this player (or the best
score, for a watcher) on the right.
-}
viewClock : Model -> Me -> Game -> Html Msg
viewClock model me game =
    let
        elapsedMs =
            if game.finished then
                game.durationMs

            else if game.waiting then
                0

            else
                clamp 0 game.durationMs (round (model.now - model.clockStart))

        left =
            game.durationMs - elapsedMs

        score =
            case List.filter (\p -> Just p.id == me) (resultPlayers game) of
                player :: _ ->
                    player.score

                [] ->
                    List.maximum (List.map .score (resultPlayers game)) |> Maybe.withDefault 0
    in
    div [ id "whack-clock", class "ms-auto flex gap-4 pe-2 max-lg:landscape:ms-0 max-lg:landscape:gap-6 max-lg:landscape:pe-0 max-lg:landscape:ps-2 lg:order-2 lg:ms-0 lg:grid lg:grid-cols-2 lg:gap-0 lg:divide-x rtl:lg:divide-x-reverse lg:divide-slate-200 lg:rounded-2xl lg:bg-white lg:py-3 lg:pe-0 lg:shadow-sm lg:ring-1 lg:ring-slate-200 dark:lg:divide-white/10 dark:lg:bg-white/5 dark:lg:shadow-none dark:lg:ring-white/10" ]
        [ div [ class "flex flex-col items-center justify-center max-lg:landscape:items-start" ]
            [ span [ class "text-[0.625rem] font-medium tracking-wide text-slate-400 uppercase lg:text-xs" ] [ text (tr model.texts "time left") ]
            , span
                [ id "whack-time"
                , class "text-lg leading-tight font-light tabular-nums lg:text-3xl"
                , classList
                    [ ( "text-slate-700 dark:text-slate-100", left > 10000 || game.finished )
                    , ( "text-red-500", left <= 10000 && not game.finished )
                    ]
                ]
                [ text (formatTime left) ]
            ]
        , div [ class "flex flex-col items-center justify-center max-lg:landscape:items-start" ]
            [ span [ class "text-[0.625rem] font-medium tracking-wide text-slate-400 uppercase lg:text-xs" ] [ text (tr model.texts "score") ]
            , Html.Keyed.node "span"
                [ class "text-xl leading-tight font-bold tabular-nums lg:text-4xl lg:leading-none"
                , classList
                    [ ( "text-octo-indigo dark:text-octo-indigo-light", score >= 0 )
                    , ( "text-red-500", score < 0 )
                    ]
                ]
                [ ( String.fromInt score
                  , span [ id "whack-score", class "whack-score inline-block" ] [ text (String.fromInt score) ]
                  )
                ]
            ]
        ]


{-| Show the time as seconds and tenths, for example "0:19.4".
-}
formatTime : Int -> String
formatTime ms =
    let
        seconds =
            ms // 1000
    in
    String.fromInt (seconds // 60)
        ++ ":"
        ++ String.padLeft 2 '0' (String.fromInt (modBy 60 seconds))
        ++ "."
        ++ String.fromInt (modBy 10 (ms // 100))


viewWaiting : Texts -> Game -> Html Msg
viewWaiting texts game =
    div
        [ id "whack-waiting"
        , class "absolute inset-0 flex flex-col items-center justify-center gap-3 rounded-2xl bg-octo-navy/80 p-4 text-center text-white"
        ]
        [ p [ class "text-3xl font-semibold" ] [ text (tr texts "Waiting for players") ]
        , p [ id "whack-waiting-count", class "text-lg tabular-nums opacity-80" ]
            [ text
                (tf texts
                    "{players} of {needed} players are in"
                    [ ( "players", String.fromInt (List.length game.players) )
                    , ( "needed", String.fromInt game.playersNeeded )
                    ]
                )
            ]
        , p [ class "text-sm opacity-60" ] [ text (tr texts "Send the link to the other player. The game starts when both of you are in.") ]
        ]


viewCountdown : Int -> Html Msg
viewCountdown seconds =
    div
        [ id "whack-countdown"
        , class "pointer-events-none absolute inset-0 flex items-center justify-center rounded-2xl bg-octo-navy/40"
        ]
        [ Html.Keyed.node "div"
            []
            [ ( String.fromInt seconds
              , p [ class "countdown-pop text-9xl font-bold text-white tabular-nums drop-shadow-lg" ] [ text (String.fromInt seconds) ]
              )
            ]
        ]


{-| The text between the end of a game and the result screen.
-}
viewTimeUp : Texts -> Html Msg
viewTimeUp texts =
    div
        [ id "whack-time-up"
        , class "absolute inset-0 z-10 flex items-center justify-center rounded-2xl bg-octo-navy/40 p-4"
        ]
        [ p [ class "countdown-pop text-center text-5xl font-bold text-white drop-shadow-lg sm:text-7xl" ] [ text (tr texts "Time's up!") ] ]


countsText : Texts -> Game -> String -> String
countsText texts game playerId =
    case List.filter (\c -> c.id == playerId) game.counts of
        c :: _ ->
            String.join " · "
                ([ plural texts "{count} hits" c.hits
                 , plural texts "{count} misses" c.misses
                 , plural texts "{count} bombs" c.bombs
                 ]
                    ++ (if versus game then
                            [ plural texts "{count} gifts" c.gifts ]

                        else
                            []
                       )
                )

        [] ->
            ""


viewResult : Model -> Me -> Game -> Html Msg
viewResult model me game =
    let
        texts =
            model.texts

        players =
            resultPlayers game

        solo =
            List.length players == 1

        -- A solo game has no message: the "Time's up!" text was on the
        -- screen before the result, and the score is the first line.
        message =
            case ( solo, winners players ) of
                ( True, _ ) ->
                    Nothing

                ( False, [ winner ] ) ->
                    if Just winner.id == me then
                        Just (tr texts "You win!")

                    else
                        case winner.name of
                            Just name ->
                                Just (tf texts "{name} wins!" [ ( "name", name ) ])

                            Nothing ->
                                Just (tf texts "The {color} player wins!" [ ( "color", tr texts winner.colorName ) ])

                ( False, _ ) ->
                    Just (tr texts "It's a tie!")

        ranked =
            List.reverse (List.sortBy .score players)
    in
    div
        [ id "whack-result"
        , class "absolute inset-0 z-10 flex flex-col items-center justify-center gap-4 rounded-2xl bg-octo-navy/75 p-4 text-white backdrop-blur-sm"
        ]
        [ case message of
            Just line ->
                p [ class "text-3xl font-semibold" ] [ text line ]

            Nothing ->
                text ""
        , if solo then
            div [ id "whack-final-score", class "flex flex-col items-center gap-1" ]
                (List.head players
                    |> Maybe.map
                        (\player ->
                            [ p [ class "text-4xl font-bold tabular-nums" ] [ text (plural texts "{count} points" player.score) ]
                            , p [ class "text-sm tabular-nums opacity-70" ] [ text (countsText texts game player.id) ]
                            ]
                        )
                    |> Maybe.withDefault []
                )

          else
            ol [ id "whack-final-scores", class "flex flex-col gap-1 text-sm" ]
                (List.map
                    (\player ->
                        li [ class "flex items-center gap-2" ]
                            [ span [ class "flex-1" ] [ text (playerName texts me player) ]
                            , span [ class "ps-6 tabular-nums opacity-60" ] [ text (countsText texts game player.id) ]
                            , span [ class "ps-4 font-semibold tabular-nums" ] [ text (String.fromInt player.score) ]
                            ]
                    )
                    ranked
                )
        , if model.guest && me /= Nothing then
            Html.node "octo-sign-in" [ id "whack-sign-in", class "mb-2 text-sm text-white/70" ]
                (withLink texts
                    "{sign_in} to keep your scores."
                    "sign_in"
                    (a [ href "/signin", class "font-medium text-white underline underline-offset-4 transition hover:text-octo-mist" ] [ text (tr texts "Sign in") ])
                )

          else
            text ""
        , if me == Nothing then
            text ""

          else
            button
                [ id "whack-play-again"
                , class "rounded-full bg-white px-6 py-2.5 font-medium text-octo-indigo shadow-lg transition hover:bg-octo-mist"
                , onClick Restart
                ]
                [ text (tr texts "Play again") ]
        , a
            [ id "whack-leaderboards-link"
            , href model.settingsUrl
            , class "text-sm font-medium text-white/80 underline-offset-4 transition hover:text-white hover:underline"
            ]
            [ text (tr texts "Best results") ]
        , let
            -- In a game with other players, a player starts the next game for all of them
            ( element, action ) =
                if me /= Nothing && List.length game.players > 1 then
                    ( button, onClick StartNextGame )

                else
                    ( a, href model.nextGame.path )
          in
          element
            [ id "whack-next-game"
            , action
            , class "group flex flex-col items-center gap-1.5 text-white"
            ]
            [ span [ class "text-sm text-white/70" ] [ text (tr texts (orLabel model.nextGame)) ]
            , span [ class "flex items-center gap-2.5 text-lg font-semibold" ]
                -- The images are for a light background, so the image is
                -- on a white tile
                [ span [ class "flex size-9 shrink-0 items-center justify-center rounded-xl bg-white" ]
                    [ img [ id "whack-next-game-icon", src model.nextGame.icon, alt "", class "size-7" ] [] ]
                , span [ class "underline-offset-4 group-hover:underline" ] [ text model.nextGame.name ]
                , span [ class "inline-block transition group-hover:translate-x-0.5 rtl:-scale-x-100 rtl:group-hover:-translate-x-0.5" ] [ text "→" ]
                ]
            ]
        , p [ id "whack-feed", class "mt-2 max-w-sm text-center text-sm leading-10 text-white/80" ]
            [ a
                [ href model.donateUrl
                , target "_blank"
                , rel "noopener"
                , class "group mx-1 inline-flex items-center gap-1.5 whitespace-nowrap rounded-full bg-octo-orange px-4 py-1.5 align-middle leading-5 font-semibold text-white shadow-lg shadow-octo-orange/30 transition hover:bg-octo-orange-light"
                ]
                [ span [ class "hero-heart-solid size-4 transition group-hover:scale-110" ] []
                , text (tr texts "Support the author")
                ]
            ]
        ]


{-| The English text above the next game of a result
-}
orLabel : NextGame -> String
orLabel nextGame =
    if nextGame.isNew then
        "Or try"

    else
        "Or play"



-- MAIN


main : Program Flags Model Msg
main =
    Browser.element
        { init = init
        , view = view
        , update = update
        , subscriptions = subscriptions
        }


boolAttribute : Bool -> String
boolAttribute value =
    if value then
        "true"

    else
        "false"
