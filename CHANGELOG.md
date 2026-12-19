# Changelog

Wszystkie istotne zmiany w panelu iPad (iOS 10) są dokumentowane w tym pliku.

## [11.13.48] — 2026-12-19

### Naprawione
- **Tryb świąteczny nie włączał się na iPadzie.** Przełączanie motywu (`setTheme`, wywoływane przy starcie i przy zmianie koloru) nadpisywało klasy strony i kasowało `xmas`, a tryb świąteczny sprawdzał tylko zmianę sezonu, więc klasy nie przywracał. Teraz motyw zachowuje tryb świąteczny, a co 30 s tryb sam się przywraca, gdyby coś go zdjęło.

## [11.13.47] — 2026-12-19

### Powiadomienia na panelu 🔔
- **Pasek powiadomień u góry ekranu** (najwyżej 3 naraz, reszta jako „+N więcej”):
  - 🧺 **pralka** / 👕 **suszarka** skończyła (przejście z pracy do `end`), ⚠️ błąd urządzenia,
  - 🖨️ **wydruk 3D gotowy** / błąd druku (K1C),
  - 🧊 **drzwi lodówki lub zamrażarki otwarte** dłużej niż 2 min, z licznikiem minut (alarm, czerwony),
  - 🚗 **Volvo niezamknięte** albo **otwarte okno/drzwi/bagażnik/szyberdach** dłużej niż 10 min.
- Zdarzenia (koniec prania, wydruk) czekają, aż stukniesz „OK”. Stany (otwarte drzwi, niezamknięte auto) znikają same, gdy problem minie, a „ukryj” chowa je do następnej zmiany.
- Nowe powiadomienie w dzień rozjaśnia wygaszony panel. W nocy alarmy pojawiają się na czerwono na nocnym zegarze, bez rozjaśniania ekranu.
- Po uruchomieniu panelu stany sprzed startu nie wywołują powiadomień, np. pralka, która już wcześniej skończyła.

## [11.13.46] — 2026-12-19

### Tryb świąteczny 🎄
- **Girlanda lampek nad nagłówkiem**: kolorowe żarówki na przewodzie, które świecą i migają, gdy choinka (`switch.ekspres_socket_2`) jest włączona. Przy zgaszonej choince lampki też są zgaszone.
- **Świąteczne kolory**: złote akcenty zamiast zwykłego koloru, czerwono-zielona poświata w tle i kilka delikatnych płatków śniegu. Wszystko statyczne, więc bez kosztu wydajności.
- **Odliczanie w nagłówku**: „Do Wigilii: 5 dni”, „Jutro Wigilia!”, „Wesołych Świąt!” (24–26.12), „Do Sylwestra…”, „Dziś Sylwester!”, „Szczęśliwego 2027!” (1–6.01).
- **Nocny zegar**: nad godziną choinka, która świeci, gdy prawdziwa jest włączona, a pod datą odliczanie.
- Włącza się sam od 1 grudnia do 6 stycznia. Można to zmienić w ☰ → Ściemnianie ekranu → Tryb świąteczny (automatycznie / zawsze / wyłączony).

## [11.13.45] — 2026-12-19 (wymaga aplikacji HA Panel 1.1)

### Kamery natywnie
- **Aplikacja HA Panel 1.1: podgląd kamery na żywo na pełnym ekranie, wyświetlany natywnie.** Strumień z HA dekoduje system w tle, od razu w rozmiarze ekranu, i pokazuje zawsze najnowszą klatkę. Przeglądarka nie zapycha się przy tym MJPEG-iem, a panel pod spodem przestaje pobierać migawki.
  - W aplikacji stuknięcie w kafel kamery na stronie głównej albo w kamerę w zakładce Kamery otwiera podgląd. Stuknięcie zamyka, przesunięcie w bok przełącza Front ↔ Tył. Podgląd sam zamyka się po 10 min.
  - Gdy obraz stanie, aplikacja łączy się ponownie z nowym tokenem kamery. Ekran nie gaśnie, dopóki podgląd jest otwarty.
- W Safari i w starej aplikacji 1.0 bez zmian: kafel otwiera zakładkę Kamery, a stuknięcie przełącza migawki na MJPEG.

## [11.13.44] — 2026-12-19

### Na żywo
- **Stałe połączenie z Home Assistantem (WebSocket, `subscribe_entities`).** HA sam wysyła zmiany tylko tych ~120 encji, których używa panel. Furtka, światła, choinka, temperatury i ruch zmieniają się na ekranie od razu, zamiast nawet 15 s później. Gdy nic się nie dzieje, iPad nic nie pobiera.
- Odpytywanie co 15 s i czujnika ruchu co 2,5 s działa teraz tylko jako zapas: gdy połączenie padnie (wznawiane co 5 s… 60 s) albo przeglądarka go nie obsługuje. Przy połączeniu na żywo pełne odświeżenie co 5 min.
- Ekran przerysowuje się najwyżej co 1,5 s, bo liczniki mocy zmieniają się co sekundę. Przy wygaszonym ekranie nic się nie rysuje (w nocy tylko zegar).
- Działa w aplikacji HA Panel i w Safari, bez ponownej instalacji aplikacji.

## [11.13.43] — 2026-12-19

### Szybciej
- **Panel pobiera z HA tylko swoje encje (ok. 27 KB zamiast ok. 630 KB co 15 s).** `/api/states?filter_entity_id=…` ignoruje filtr i zwraca wszystkie 1229 encji, więc iPad co 15 sekund pobierał i parsował setki kilobajtów. Teraz używa szablonu `POST /api/template` z listą tylko tych ~120 encji. Jeśli HA odrzuci szablon, panel sam wraca do starej metody. Mniej przycięć, mniej pamięci, szybsze reakcje.
- **Choinka na iPadzie 4 miga skokowo** (jak prawdziwe lampki), zamiast płynnie zmieniać jasność 60 razy na sekundę. Wygląda tak samo, a ekran nie jest ciągle przerysowywany.

## [Aplikacja iOS 1.0] — 2026-12-19

### Dodane
- **Natywna aplikacja HA Panel** w [`ios-app/`](ios-app/) — pełnoekranowy WKWebView z panelem dla iPada 4 (iOS 10, armv7). Ekran nie gaśnie, nie ma paska Safari, strona sama się przeładowuje po zerwaniu połączenia, a panel naprawdę przyciemnia podświetlenie. Menu: przytrzymaj trzema palcami przez 2 s.
- **Instalator przez Wi-Fi** (`ios-app/ota/server.py`) do iPada na ścianie: certyfikat lokalnego CA, odczyt UDID, instalacja `itms-services` i wysyłanie raportów awarii z iPada do Maca.

### Naprawione
- Wersja armv7 jest kompilowana w trybie ARM. Nowy linker Xcode zapisuje punkt startowy bez bitu Thumb, przez co na iOS 10 aplikacja padała z SIGILL.

Panel (`ipad.html`) bez zmian, więc wersja BUILD zostaje 11.13.42.

## [11.13.42] — 2026-12-19

### Dodane
- **Tryb nocny** (domyślnie 23:00–6:00, ustawienie w ☰ → Ściemnianie, puste = wyłączony). Wygaszony ekran pokazuje zamiast czerni przygaszony duży zegar z datą, temperaturą na zewnątrz i w salonie, stanem furtki i auta (na czerwono, gdy otwarte) oraz przypomnieniem, gdy choinka świeci. Ruch w nocy nie rozjaśnia panelu, tylko dotyk. HA odpytywany co minutę zamiast co 15 s, czujnik ruchu co 30 s zamiast 2,5 s, kamery wstrzymane. Zegar co pół minuty lekko się przesuwa.
- **Prawdziwe przyciemnianie podświetlenia w aplikacji HA Panel** — przy wygaszeniu jasność spada na minimum, po dotknięciu wraca do Twojej (w nocy do 35%). W Safari (ikona na ekranie początkowym) zostaje sama czarna warstwa, jak dotąd.

## [11.13.41] — 2026-12-19

### Zmienione
- **Kamery płynniej na iPadzie 4.** Źródłem są teraz kamery z Frigate (`camera.front_2`, `camera.tyl_2`): Frigate trzyma ostatnią klatkę w pamięci i oddaje ją od ręki, zamiast budzić kamerę EZVIZ przy każdej migawce. Gdy Frigate jest niedostępny, panel sam wraca na `camera.front` / `camera.tyl`.
- Migawki pobierane w rozmiarze kafla (`width`/`height` w `camera_proxy`, maks. 1280 px) zamiast pełnej rozdzielczości — mniej danych i dekodowania na A6X.
- Odświeżanie co ~1 s zamiast co 3 s; następna klatka dopiero po przyjściu poprzedniej.
- Gotowa klatka jest podmieniana w całości zamiast ponownego ustawiania `src` — bez drugiego pobrania tego samego obrazu i bez mignięć.
- Encje Frigate dopisane do `POLL_IDS`.

## [11.13.40] — 2026-12-19

### Zmienione
- **Lodówka w jednym kafelku** — jedna ikona lodówki z zamrażarką (SVG zamiast emoji 🧊, którego iOS 10 nie ma) i obie temperatury obok siebie; kafel zajmuje teraz jedno pole siatki zamiast dwóch.

### Dodane
- **Choinka** (`switch.ekspres_socket_2`) — kafel na widoku Dom obok lodówki. Włączona: kolorowe lampki migoczą, świeci gwiazda, kafel się podświetla. Wyłączona: choinka ze zgaszonymi lampkami. Dotknięcie włącza/wyłącza. Encja dopisana do `POLL_IDS` (wcześniej jej brakowało, więc stan był zawsze „--”); karta Choinka z prawej kolumny usunięta.

## [11.13.39] — 2026-11-09

### Dodane
- **Oświetlenie Poddasza z włącznika Aqara S1E** (integracja Xiaomi Home) — w widoku Poddasze sekcja „💡 Oświetlenie (S1E)" z trzema przyciskami: Reflektor, Środkowy, Prawy (`switch.s1e_poddasze_*`), włącz/wyłącz ze stanem; encje dopisane do `POLL_IDS`.

## [11.13.38] — 2026-11-08

### Zmienione
- **Jakość powietrza — zapas z Sensor.Community 52067.** InPost usunął strony paczkomatów i integracja InPost Air nie podaje danych. Gdy Paczkomat WOL02BAPP nie ma danych, PM2.5/PM10, % normy (25/50 µg/m³), wykres i Indeks PL (liczony z progów GIOŚ, gorszy z PM2.5/PM10) biorą się z czujnika Sensor.Community 52067. Kafel „Paczkomat" pokazuje wtedy „Powietrze": PM2.5, PM10, indeks. Po powrocie danych InPost wszystko samo wraca na Paczkomat. Dodany poziom „Dostateczny".

## [11.13.37] — 2026-10-18

### Naprawione
- **Brama znów działa** — przekaźnik CozyLife wrócił do HA (integracja CozyLife Local, ta sama encja `switch.smart_switch_b78c`). Karta pokazuje „Naciśnij" / „Impuls…" zamiast „Zamknięta" / „Otwarta": przekaźnik jest impulsowy i HA nie zna położenia bramy.

## [11.13.36] — 2026-10-18

### Dodane
- **Szafa wiatrołap** (`switch.szafa_wiatrolap`, gniazdko IKEA) — kafelek w sekcji Wiatrołap (zakładka Ogród) z włącz/wyłącz i stanem; encja dopisana do `POLL_IDS`. W `dasbord/dom.yaml` dodana do widoku Wiatrołap.

## [11.13.35] — 2026-10-18

### Zmienione
- **Lodówka obok Poddasza** — karta lodówki przeniesiona do siatki pokoi jako szeroki kafelek (2 kolumny) w wolnym miejscu po usunięciu Ogrzewania: lodówka i zamrażarka obok siebie.
- **„Bieganie dziś" (ZeroMiekiszon) na całą szerokość** pod poborem mocy.

## [11.13.34] — 2026-10-18

### Usunięte
- **Ogrzewanie (piec DIYLESS)** — w domu nie ma już tego ogrzewania: usunięty kafelek „Ogrzewanie" (CO/CWU) z ekranu Dom, zakładka „Ogrzewanie" z menu, cały widok z pokrętłami, kod JS i style oraz encje `diyless_thermostat_3_*` z odpytywania HA. Zapamiętany widok „ogrzewanie" otwiera teraz Dom.

## [11.13.33] — 2026-10-18

### Naprawione
- **Karta śmieci: „błąd 400"** — zapisany w ☰ kalendarz już nie istniał (HA odpowiada 400 „Entity not found"). Domyślny kalendarz to teraz `calendar.proj_marcin_gmail_com` (tam są „Odbiór odpadów"); przy 400/404 karta sama wraca do domyślnego i czyści zły wpis.
- Karta bierze tylko wydarzenia o odpadach (kalendarz Google ma też inne wpisy), kilka frakcji tego samego dnia pokazuje razem (np. „Popiół + Bio / zielone"). Dodany typ „Popiół".

## [11.13.32] — 2026-10-18

### Zmienione
- **„Bieganie dziś" z ZeroMiekiszon** — karta czyta plan z kalendarza `calendar.zeromiekiszon_treningi_marcin` zamiast pustego `calendar.bieganie` (stary wpis `calendar.bieganie` zapisany w ☰ jest ignorowany). Gdy dziś wolne, karta pokazuje najbliższy trening z 7 dni. Tapnięcie karty otwiera ZeroMiekiszon (HRV, dieta, tydzień) z powrotem do panelu.

## [11.13.31] — 2026-10-18

### Dodane
- **Karta Volvo XC60 zamiast Spotify** (Dom, prawa kolumna) — zamek (kolor stanu), zasięg dużymi cyframi, paliwo z paskiem baku, lokalizacja (w domu / poza domem), przebieg, dni do serwisu, licznik otwartych drzwi/okien/klapy, płyn do spryskiwaczy. Przyciski: zamknij, mignij światłami i nagrzej (silnik 15 min) — dwa ostatnie z potwierdzeniem; otwierania auta celowo brak. Encje integracji Volvo dopisane do `POLL_IDS`.

### Zmienione
- **Spotify zniknęło z ekranu Dom** — zostaje zakładka Muzyka. Pasek postępu Spotify nie blokuje już mini-odtwarzacza, gdy na Dom nie ma karty Spotify.

### Naprawione
- **Kamery: blokada IP iPada (HTTP 403)** — `camera_proxy` / `camera_proxy_stream` dostawały w `?token=` token logowania zamiast tokenu kamery (atrybut `access_token`). HA liczył każde takie żądanie jako nieudane logowanie i po serii prób banował IP iPada. Teraz używany jest `access_token` kamery; przy niedostępnej kamerze panel nie wysyła żądań, a brak strumienia przechodzi na migawki.

## [11.13.30] — 2026-09-26

### Naprawione
- **Kamera Brama (Dom)** — czarny pas nad obrazem w trybie migawek (pusty `<video>` nie był ukrywany); karta miała 312 px zamiast 162 px i przycinała kartę Spotify.
- **Paczkomat / Ogród** — wartości zaokrąglone do całości (np. 21° 69% 1013), czytelniejsze.

## [11.13.29] — 2026-09-26

### Usunięte
- **Przyciski scen** „🌙 Wieczór”, „🚪 Wyjdź”, „⭕ Wszystko off” z ekranu Dom oraz ich pola w ☰ (`ha_scene_*`).

## [11.13.28] — 2026-09-26

### Wydajność i stabilność — iPad 4 (iOS 10)
- **Nocne przeładowanie** — raz na dobę ok. 3:00 (ekran wygaszony, 10 min bez dotyku) lub po 48 h działania; tylko gdy HA odpowiada. Zapobiega zawieszeniom Safari po kilku dniach pracy 24/7.
- **Kamery: migawki zamiast MJPEG** — na iOS 10 obraz odświeżany co 3 s (`camera_proxy`); stuknięcie w kamerę na zakładce Kamery włącza podgląd na żywo („● na żywo”), ponowne stuknięcie wyłącza. Wymuszenie strumienia: `localStorage` `ha_cam_stream=1`.
- **Wygaszenie zamyka strumień MJPEG** — wcześniej połączenie działało dalej pod czarną nakładką.
- **Mniej zapisów do DOM** — `tx`/klasy świateł/żarówek zmieniane tylko przy zmianie wartości; przy wygaszonym ekranie pełne odświeżenie odkładane do wybudzenia.
- **Fala Spotify** animowana tylko na widocznej zakładce Dom.
- **Prognoza** — nieudane pobrania ponawiane coraz rzadziej (8 s → maks. 5 min) zamiast co 8–15 s.
- **CSS legacy** — małe cienie zamiast dużych rozmytych i poświat; wygaszony `#app` bez filtra `brightness` i niemalowany (`visibility:hidden`).

## [11.13.6] — 2026-06-24

### Naprawione
- **Bieganie dziś** — konfigurowalna encja kalendarza w ☰ (`ha_run`), auto-wykrywanie `calendar.*` z „bieg/run/trening”, lepsze komunikaty błędów, godzina treningu.
- **Radio MA przez HA** — poprawne wywołania `music_assistant.search` / `play_media` (bez `return_response` w body).

## [11.13.5] — 2026-06-19

### Naprawione — zakładka Muzyka (iPad 4)
- **Mini-player** — przyklejony na dole (flex), treść przewija się osobno; koniec z „dziwnym” przewijaniem playera.
- **Miganie ekranu** — propozycje Spotify cache’owane 3 min; wejście w zakładkę nie przeładowuje od zera.
- **Okładki** — leniwe ładowanie na iOS 10 (kolejno, co 120 ms); mniej sekcji/kafelków na legacy.
- **Music Assistant** — polling tylko gdy MA gra; rzadszy interwał na iPadzie 4 (8 s).
- **Player legacy** — ukryty suwak głośności w mini-playerze (mniejszy pasek).

## [11.13.3] — 2026-06-18

### Dodane
- Przycisk **↺** obok wersji — ręczna aktualizacja panelu przez HA (`shell_command.update_ipad_panel` → `git pull` + kopia plików), bez Terminala.

## [11.13.2] — 2026-06-18

### Naprawione
- **Radio — „Ładowanie stacji…”** — gdy brak ulubionych, panel ładuje bibliotekę stacji i wyszukuje popularne (FM/Radio) zamiast wisieć w nieskończoność.
- Lepsze parsowanie odpowiedzi `get_library` z Home Assistant.

## [11.13.1] — 2026-06-18

### Dodane
- **Music Assistant przez Home Assistant** — Szukaj, Radio, Biblioteka i odtwarzanie działają przez Nabu Casa (bez bezpośredniego dostępu do lokalnego IP MA).
- Automatyczne wykrywanie integracji `music_assistant` w HA (`config_entry_id`).
- Głośniki MA z encji `media_player.*` (app_id music_assistant) zamiast REST `/api/players`.
- Fallback do bezpośredniego MA URL gdy panel jest w LAN.

### Zmienione
- Pole MA URL w ☰ — opcjonalne przy dostępie zdalnym (proxy HA domyślnie).

## [11.13.0] — 2026-06-18

### Dodane — Music Assistant (pełna integracja)
- **MA Token** — pole w ☰ + nagłówek `Authorization: Bearer` we wszystkich requestach MA.
- **MA Player (encja HA)** — `media_player.*` do sterowania play/pause/next/vol przez Home Assistant (hybrid).
- Chipy **Radio** i **Biblioteka MA** w zakładce Muzyka.
- **Radio** — ulubione stacje (`music/radios/items`), wyszukiwanie stacji, `radio_mode` przy odtwarzaniu.
- **Biblioteka MA** — ostatnio grane, w trakcie (audiobooki/podcasty), ulubione utwory (Command API).
- **Mini-player** — prev/play/next + suwak głośności; hybryda MA REST + encja HA.
- Polling kolejki MA co 3 s (gdy aktywna zakładka Muzyka).
- `ha_ma_token`, `ha_ma_eid`, `ha_ma_player` w `CFG_KEYS` (eksport/import ☰).

### Zmienione
- Wyszukiwarka MA: sekcja Radio w wynikach; auth na `/api/players` i `/api/search`.
- Wybór głośnika MA synchronizowany między panelami Szukaj / Radio / Biblioteka.

## [11.12.5] — 2026-06-19

### Dodane
- **Music Assistant search** — chip „Szukaj" w zakładce Muzyka; wyszukiwarka przez MA REST API (`/api/search`).
- Wyniki w sekcjach: Utwory / Albumy / Artyści z okładkami i przyciskiem ▶.
- Lista aktywnych głośników MA jako klikalne chipsy (wybór odtwarzacza bez telefonu).
- Odtwarzanie przez `POST /api/player_queues/{player_id}/play_media`.
- Nowe pole `Music Assistant URL` w ustawieniach ☰ (zapisywane w `localStorage` jako `ha_ma_url`).
- `ha_ma_url` dodany do `CFG_KEYS` — eksport/import konfiguracji obejmuje MA URL.
- Cały kod w ES5 — kompatybilny z iOS 10 / Safari legacy.

## [11.12.4] — 2026-06-18

### Zmienione — modal ☰
- Szersza karta (do 680px na iPadzie), większe pola (16px, min. 48px wysokości).
- Układ 2-kolumnowy: łóżka; 3-kolumnowy: sceny.
- Lepsze odstępy, czytelniejsze etykiety, poprawki motywu jasnego.

## [11.12.3] — 2026-06-18

### Naprawione
- **CSS modala ☰** — przywrócone poprawki iOS 10 (`top/left/right/bottom` zamiast `inset`).

## [11.12.2] — 2026-06-18

### Naprawione
- **Modal ☰ na iOS 10** — `inset:0` zastąpione `top/left/right/bottom`, przewijanie formularza, solidne tło `.cbox`.
- **Pola konfiguracji** — wartości z `localStorage` wypełniają inputy (bez nachodzących placeholderów).

## [11.12.1] — 2026-06-18

### Naprawione
- **CSS z powrotem w `ipad.html`** — panel działa jako jeden plik; brak `ipad.css` na HA nie psuje layoutu.

## [11.12.0] — 2026-06-18

### Dodane
- **Polling z `filter_entity_id`** — tylko potrzebne encje zamiast pełnego `/api/states`.
- **`fetchBusy`** — brak nakładających się requestów przy wolnej sieci.
- **`ipad.css`** — wydzielony arkusz stylów + fallback bez `backdrop-filter` na iOS 10.
- **Banner błędu HA** — czytelny komunikat (URL, token, timeout).
- **Eksport / import konfiguracji ☰** — JSON z `localStorage`.
- **`entities.json`** — opcjonalna lista encji do pollingu (`/local/entities.json`).
- **`TESTING.md`** — checklist regresji.
- **`scripts/sync-github-desktop-git-path.ps1`** — aktualizacja PATH po update GitHub Desktop.

### Zmienione
- Generyczne placeholdery w ☰ (bez danych osobowych).
- README EN uzupełniony; screenshoty w dokumentacji.
- Skrypty HA kopiują też `ipad.css`.

### Usunięte
- `ha/configuration.yaml.full` (dane osobowe) — zastąpiony przez `configuration.yaml.example`.

## [11.11.4] — 2026-06-18

### Zmienione
- Podbicie wersji (`BUILD`, `ipad-version.json`, README).

## [11.11.3] — 2026-06-18

### Naprawione
- **Auto-aktualizacja** — banner czeka na kliknięcie „Teraz” zamiast przeładowywać stronę po 2,5 s.
- **Motyw jasny** — po restarcie panelu przywracany z `localStorage` (wcześniej zawsze `dark`).
- **Wersja w UI** — stopka ☰ i README zsynchronizowane z `BUILD`.

## [11.11.2] — 2026-06-14

### Naprawione
- **Karta pogody na Dom** — cały widget (temperatura, prognoza, ikona) otwiera zakładkę Pogoda, nie tylko słońce.

## [11.11.1] — 2026-06-14

### Dodane
- **Dom → ikona pogody** — przejście do zakładki Pogoda.
- **Dom → kamera (Brama)** — przejście do zakładki Kamery.

## [11.11.0] — 2026-06-14

### Naprawione — kamera EZVIZ
- **Koniec migania / czarnego ekranu** — brak pełnego restartu co 15 s (`fetch15`) i co 8 s (health check).
- Tylko **MJPEG + migawka** (bez HLS — stabilniejsze na iPadzie 4).
- Działający strumień **nie jest restartowany**; naprawa dopiero po 2 nieudanych próbach (~44 s).
- Przy wybudzeniu: jedno odświeżenie (bez 3× pod rząd).
- **Ostatnia klatka** zostaje — nie wraca „brak obrazu” po krótkiej przerwie.

## [11.10.0] — 2026-06-14

### Zmienione — ♪ Muzyka
- **Kolorystyka jak reszta panelu** — akcent z ☰ (emerald, indigo…), szkło, jasny/ciemny motyw.
- **Sekcje jak w Spotify** — „Przygotowano dla [imię]”, mixy playlist, „Polecane stacje” (artyści), „Ostatnie”, „Więcej tego, co lubisz”, polubione, hity.
- Więcej rzędów propozycji (do 9 sekcji z biblioteki HA).

## [11.9.0] — 2026-06-14

### Zmienione — zakładka ♪ Muzyka
- **Wygląd jak główna strona Spotify** — ciemne tło, poziome rzędy z okładkami (Ostatnie, Playlisty, Polubione…).
- **Mini‑odtwarzacz** na dole (utwór, wzmacniacz, play/pause, pasek postępu).
- **Biblioteka** — pełna lista folderów Spotify (jak ikona folderu w HA).
- Klik w playlistę → lista utworów + **▶ Odtwórz**.

## [11.8.1] — 2026-06-14

### Naprawione
- **Biblioteka Spotify** — przeglądanie przez WebSocket HA (`media_player/browse_media`), bo REST często nie zwraca listy playlist.
- Zapasowo: REST z `?return_response` (nowsze HA).

## [11.8.0] — 2026-06-14

### Dodane
- **Zakładka ♪ Muzyka** — przeglądanie biblioteki Spotify (playlisty → utwory), odtwarzanie na wybranym urządzeniu.
- Wybór wyjścia: Wzmacniacz / iPhone / MacBook (z `source_list` HA).
- W ☰: pole **Spotify — domyślne wyjście** (domyślnie „Wzmacniacz”).
- Przycisk ▶ przy playlistach — odtwarzanie całej listy bez wchodzenia w utwory.

## [11.7.6] — 2026-06-14

### Naprawione
- **Kamera po wybudzeniu** — najpierw migawka (~1 s), potem strumień; iPad 4 startuje MJPEG zamiast wolnego HLS.
- **Przygaszenie** — ostatnia klatka zostaje (nie czarny prostokąt); strumień tylko pauzowany.
- Timeout HLS/MJPEG — szybszy fallback; `camera_proxy` gdy brak `entity_picture`.
- Po wybudzeniu ruchem: od razu odświeżenie kamery + ponowne próby po 0,4 s i 2 s.

## [11.7.5] — 2026-06-14

### Dodane
- **Kamery EZVIZ (Front/Tył C8T)** — płynny strumień **HLS** w `<video>` (natywnie w Safari/iPad), potem MJPEG, na końcu migawka.

## [11.7.4] — 2026-06-14

### Dodane
- **Kamery — strumień na żywo** (MJPEG przez `camera_proxy_stream`), płynny obraz zamiast migawek co 5 s.
- Przy wygaszeniu ekranu strumień się zatrzymuje (oszczędność sieci/CPU).
- Automatyczny fallback do migawek, gdy strumień niedostępny.

## [11.7.3] — 2026-06-14

### Naprawione
- **Środkowa kolumna Dom** znów mieści się na jednym ekranie: sceny w siatce pokoi, energia elastyczna, bieganie + lodówka obok siebie.

## [11.7.2] — 2026-06-14

### Zmienione — auto-aktualizacja
- iPad **sam się przeładowuje** gdy na HA jest nowszy `ipad-version.json` (po ~2,5 s).
- Co **30 min** panel prosi HA o `shell_command.update_ipad_panel` (`git pull` + kopia plików).
- Sprawdzanie wersji co **2 min** (wcześniej 5 min).
- „Później” → wstrzymanie na 1 h (zamiast ukrywania na stałe).

**Wymaga jednorazowej konfiguracji HA** (patrz README): `git clone` + `shell_command` w `configuration.yaml`.

## [11.7.1] — 2026-06-14

### Naprawione
- **Kuchnia** — usunięte nieistniejące `light.swiatlo_kuchnia_swiatlo`; zostają Blat (`_2`) i Sufit (`_3`) wg rzeczywistych encji HA.
- **Sceny** — domyślnie puste (brak `scene.*` w HA); przyciski wyszarzone do czasu konfiguracji w ☰.

## [11.7] — 2026-06-14

### Dodane
- **Sceny na ekranie Dom** — Wieczór, Wyjdź, Wszystko off (entity_id konfigurowalne w ☰).
- **Ustawienia ☰** — Łóżko 1/2 (encja + nazwa), trzy sceny.

### Naprawione
- **Kuchnia** — dodane `light.swiatlo_kuchnia_swiatlo` (Sufit), poprawione nazwy (Blat, Sufit 3), czujnik temperatury.
- **Pralka / suszarka** przeniesione z Kuchni do **Łazienki → Pralnia**.
- **Sypialnia** — przywrócone `switch.marcin_sypialnia` / `switch.marzenka_sypialnia` (Marcin / Marzenka).
- Usunięte martwe odwołania do chipów kuchni (`ck-*`).

## [11.6.3] — 2026-06-15

### Naprawione
- Baner aktualizacji tylko gdy wersja na serwerze **nowsza** (fix pętli `11.6.2 → 11.6`).
- „Zaktualizuj” nie przeładowuje do starszej wersji.

## [11.6.2] — 2026-06-15

### Test
- Wersja testowa auto-update — po wrzuceniu `ipad-version.json` na HA iPad pokaże baner „Zaktualizuj”.

## [11.6] — 2026-06-14

### Dodane
- **Auto-aktualizacja** — panel co 5 min sprawdza `/local/ipad-version.json`; baner „Zaktualizuj” / „Później” gdy jest nowsza wersja na serwerze.
- **`ipad-version.json`** — mały plik wersji do wdrożenia obok `ipad.html` w `/config/www/`.
- **Skrypt HA** — `scripts/ha-update-panel.sh` + przykład `ha/shell_command.example.yaml` (git pull co 6 h).

### Ulepszone
- Przycisk ↺ wymusza przeładowanie z cache-bust (`?v=…&_=timestamp`).
- **Bezpieczeństwo (repo publiczne)** — usunięto domyślne IP i encje osobiste; Spotify, TV, śmieci i ruch konfigurowalne w ustawieniach panelu (`localStorage`).

### Techniczne
- Wersja build: `v11.6`
- Przy każdej nowej wersji podbij: `BUILD` w JS, `<!-- build -->`, `#ver`, **`ipad-version.json`**

## [11.5] — 2026-06-14

### Dodane
- **Wywóz śmieci** — kafelek z kalendarza (domyślnie `calendar.trash`, konfigurowalny): data, typ odpadów, kolorowa ikona kosza.
- **Zakładka Pogoda** — pełna strona prognozy: hero, statystyki, prognoza godzinowa i dzienna, opady, kierunek wiatru.
- **Wschód / zachód słońca** na głównej karcie pogody (encja `sun.sun`).
- **Pasek postępu Spotify** — czas utworu i płynna aktualizacja co sekundę.
- **Prognoza 5-dniowa** na ekranie Dom — min/max temperatura i prawdopodobieństwo opadów.
- **Kalendarz biegania** — wydarzenia z `calendar.bieganie` na dziś.

### Ulepszone
- **Spotify** — ikony SVG (play/pause/prev/next) zamiast emoji; szybsza animacja equalizera (`transform: scaleY`).
- **Światła** — optimistic UI (natychmiastowa reakcja po tapnięciu); cały kafelek pokoju „świeci” gdy światło włączone.
- **Kamery** — zamrożenie odświeżania przy przygaszonym ekranie; wymuszone odświeżenie po wybudzeniu (fix czarnego obrazu na iOS 10).
- **Prognoza pogody** — fallback WebSocket gdy REST API nie działa na iOS 10; zawsze 5 kafelków (placeholdery gdy brak danych).
- **Layout** — spacing przez `margin` zamiast `gap` (kompatybilność iOS 10); niższy dolny pasek (AQ, Paczkomat, Ogród, śmieci).
- **Lodówka** — poprawna encja zamrażarki (`sensor.lodowka_freezer_temperature`) i etykieta „Zamrażarka”.

### Techniczne
- Wersja build: `v11.5`
- Główny plik produkcyjny: `ipad.html` (poprzedni stabilny: `ipad-v10.5.html`)
