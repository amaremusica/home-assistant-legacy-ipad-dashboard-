# HA Panel — aplikacja na iPada 4 (iOS 10.3.3)

Natywne opakowanie (WKWebView) dla [home-assistant-legacy-ipad-dashboard](https://github.com/amaremusica/home-assistant-legacy-ipad-dashboard-).
Ładuje `http://<HA>:8123/local/ipad.html`, więc auto-update panelu z Gita działa jak dotąd.

Co daje względem „Dodaj do ekranu początkowego”:
- ekran nigdy nie gaśnie (niezależnie od Autoblokady),
- automatyczne ponowienie, gdy HA nie odpowiada, i restart po zabiciu WebKita przez brak RAM,
- adres HA w aplikacji lub w Ustawieniach iOS → HA Panel,
- menu: **przytrzymaj 3 palcami przez 2 s** (odśwież / zmień adres).
- prawdziwe przyciemnianie podświetlenia: panel (od v11.13.42) woła `webkit.messageHandlers.hapanel.postMessage({brightness: 0..1 | 'restore'})` przy wygaszaniu i w trybie nocnym; po wyjściu z aplikacji jasność wraca do Twojej.

## Budowanie (obecny Xcode, bez VM)

Nowe SDK nie mają bibliotek armv7, więc `build.sh` raz pobiera stare `iPhoneOS14.5.sdk` (theos/sdks) do `.sdk/`.

```bash
./build.sh                                   # BUNDLE_ID=... ./build.sh, żeby zmienić ID
./sign.sh                                    # albo: ./sign.sh profil.mobileprovision
```

Wynik: `build/HAPanel.ipa` (armv7 + arm64, iOS 10+).

## Jednorazowo: dodaj iPada do konta deweloperskiego

1. Podłącz iPada kablem i odczytaj UDID: Finder → iPad → kliknij tekst pod nazwą, aż pojawi się UDID (albo `idevice_id -l`).
2. developer.apple.com → Certificates, IDs & Profiles → **Devices → +**, wklej UDID.
3. Odśwież profil: Xcode → Settings → Accounts → zespół → **Download Manual Profiles**.
   Profil „iOS Team Provisioning Profile: *” dostanie nowe urządzenie (albo zrób w portalu profil *iOS App Development* dla `pl.amaremusica.hapanel`).
4. `./sign.sh` — na końcu wypisze UDID-y z profilu; Twój iPad musi tam być.

## Instalacja na iPadzie

```bash
brew install ideviceinstaller
ideviceinstaller -i build/HAPanel.ipa
```

(Xcode 27 nie obsługuje już urządzeń z iOS 10, dlatego `ideviceinstaller`.) Za pierwszym razem odblokuj iPada i kliknij „Zaufaj” temu komputerowi.

Profil deweloperski jest ważny rok — potem `./sign.sh` z nowym profilem i ponowna instalacja.

## Natywny podgląd kamer (1.1)

Strona wysyła `postMessage({cam:{list:[{name,url}],index}})`, a aplikacja otwiera pełnoekranowy podgląd MJPEG (`camera_proxy_stream`). Dekodowanie odbywa się w tle przez ImageIO, w rozmiarze ekranu. Po zerwaniu połączenia aplikacja pyta stronę o świeży adres przez `window.haNativeCamUrl(i)` i powiadamia ją przez `window.haNativeCam(true|false)`, żeby panel nie gasił ekranu i wstrzymał swoje migawki.

## Instalacja przez Wi-Fi (iPad na ścianie, bez kabla)

1. Na Macu uruchom `python3 ota/server.py <IP-Maca>`. Przy pierwszym uruchomieniu utworzy lokalne CA w `ota/certs/`. Tego katalogu nie ma w repozytorium, bo zawiera klucze prywatne.
2. Na iPadzie otwórz w Safari `http://<IP-Maca>:8000`:
   - **Krok 1:** zainstaluj certyfikat, potem włącz go w Ustawienia → Ogólne → To urządzenie → Ustawienia zaufania certyfikatów.
   - **Krok 2:** profil UDID. Numer pokaże się w terminalu i zapisze w `ota/udid.txt`. Dodaj go w portalu Apple (Devices), utwórz profil Development z tym urządzeniem i uruchom `./sign.sh profil.mobileprovision`.
   - **Krok 3:** „Zainstaluj HA Panel”.
3. Gdy aplikacja się zamyka, skopiuj na iPadzie raport z Ustawienia → Prywatność → Diagnostyka i użycie. Wklej go na stronie instalatora, a trafi do `ota/crash-*.txt`.

Profil Development jest ważny rok. Po jego wygaśnięciu odnów go, uruchom `./sign.sh` i zainstaluj ponownie (krok 3).

**Uwaga (Xcode 15+):** wersja armv7 musi być skompilowana z `-marm`. `build.sh` robi to sam. Bez tego dyld z iOS 10 skacze do kodu Thumb w trybie ARM i aplikacja od razu pada z SIGILL.
