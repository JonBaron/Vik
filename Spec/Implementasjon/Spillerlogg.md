# Spillerlogg (#172)

Hvert samfunn har sin egen logg fra første tur, også før gården er grunnlagt. `ObserverLog` (autoload) tar imot linjene.

## Kall

- `log(msg)` er global diagnostikk: turbanner, kart, feil som ikke tilhører ett samfunn. Den skrives til `debug.txt` og til den korte bufferen panelet leser.
- `log_player(player_id, msg)` og `log_players(ids, msg)` skriver linjen på de samfunnene. Id-en settes der kallet skjer. Teksten parses ikke for navn.
- `recent(player_id, limit)` og signalet `player_message_logged` er lesekontrakten for visning. Visningen leser minnet, ikke filene.
- `message_logged` og `get_all()` er beholdt for simulatoren. Visning i 3D er hover på langhus (#173).

## Filer

Bare feilsøkingsbygg utenfor web skriver tekst. Ett nytt spill, eller innlasting av en lagring, åpner en ny mappe og lar de gamle ligge:

`user://logs/spill_<tid>_<unik_id>/player_1.txt`

`player_N` følger rekkefølgen i `GameSession.players` (1-basert). Hodet i filen har seed, spiller-id, navn og økt. En innlasting har også stien til lagringsfilen. Hver linje starter med år og tur. Mappenavnet bruker ikke spill-RNG.

Godot legger `user://` i appdata. På Linux er det `~/.local/share/godot/app_userdata/Vik/logs/`.

`GameLog` (JSON-omspilling) er uendret.

## Minne

Hvert samfunn og den globale bufferen beholder de siste 200 linjene. Eldre linjer faller ut av minnet. Filer appendes og skrives ikke om.
