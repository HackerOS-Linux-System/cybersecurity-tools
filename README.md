# Cybersecurity Tools — co to jest?

Kompletny ekosystem własnych narzędzi cyberbezpieczeństwa HackerOS, napisanych
niemal wyłącznie we własnych językach projektu: **H#**, **HackerScript** i
**Hacker Lang**.

> Wszystkie narzędzia służą do pracy na systemach, do których masz prawo
> dostępu (własnych lub z pisemną zgodą właściciela). To zestaw defensywny /
> edukacyjny — audyty, detekcja, twardnienie konfiguracji — a nie zestaw do
> ataku na cudzą infrastrukturę.

## Skład pakietu (39 narzędzi + launcher `cybersec`)

| Język | Udział | Liczba |
|---|---|---|
| H# | ~56% | 22 (+ `cybersec` w `wrapper/`) |
| HackerScript | ~38% | 14 |
| Hacker Lang | ~8% | 3 (pojedynczy plik `.hl` na narzędzie) |

### H# (`source-code/<tool>/src/main.h#`, budowane przez `bit build`)
- **eic** — Isolation Cell: sandbox do uruchamiania niezaufanych binariów (izolacja sieci, trace)
- **eiq** — Everywhere Is Quiet: detektor ingerencji w logi / anti-forensics
- **eiv** — skaner rekonesansu SCADA/IoT/Web3 (przepisany z Odin; warstwa sieciowa na hex + `/dev/tcp`/`/dev/udp` zamiast literałów bajtowych)
- **bph** — kontenerowe laboratorium pentestowe (Kali/BlackArch) + `own-tools`; konsolidacja dawnego backendu Odin + CLI Crystal + TUI Go + skryptu Python w jeden plik H#
- **hashkit** — hashe, HMAC, weryfikacja plików, entropia, identyfikacja hashy
- **rip** — kalkulator IPv4/CIDR i pomocnik DNS
- **hct** — menedżer narzędzi w kontenerach (`hct install metasploit`, `hct run nmap ...`, `hct shim`) — koncepcja „narzędzie jak natywne, silnik w kontenerze” z Podman/Docker
- **portwatch** — skaner portów TCP z porównaniem do zapisanej bazowej linii
- **tlscheck** — audyt certyfikatu i protokołów TLS
- **hdrcheck** — audyt nagłówków bezpieczeństwa HTTP i ciasteczek
- **fim** — monitor integralności plików (manifesty SHA-256)
- **logsift** — analiza logów SSH (brute-force) i logów dostępu web
- **sshaudit** — audyt hardeningu `sshd`
- **secretscan** — skaner wyciekniętych danych uwierzytelniających (wynik maskowany)
- **sysharden** — audyt hardeningu jądra/sieci/kont Linuksa
- **jam** — DETEKTOR zalewu deauth Wi-Fi (defensywny, nie atakujący)
- **netwatch** — podgląd połączeń i nasłuchujących gniazd na żywo
- **wificheck** — sanity-check konfiguracji Wi-Fi/AP
- **phishcheck** — heurystyczny checker URL-i i nagłówków e-mail pod kątem phishingu
- **userguard** — audyt kont lokalnych: dodatkowe UID 0, puste/MD5 hasła, sudoers NOPASSWD, uprawnienia home i `authorized_keys`
- **suidscan** — audyt SUID/SGID, capabilities i plików world-writable; `--save` / `--diff` względem bazowej linii
- **fwcheck** — audyt zapory (nftables / iptables / ufw / firewalld): polityka domyślna, ryzykowne porty, IPv6
- **cybersecurity-cli** (`csec`) — centralny launcher listujący i uruchamiający całą paczkę

### HackerScript (`source-code/<tool>/cmd/main.hcs`, budowane przez `hackerc build` → Rust/Cargo)
`passforge`, `walldesign`, `cryptolab`, `netmap`, `dnsshield`, `backupaudit`,
`licwatch`, `ratrace`, `robotsaudit`, `cveradar`, `dockerlint`, `cronaudit`,
`jwtinspect`, `typosquat`

### Hacker Lang (`source-code/<tool>/main.hl`, uruchamiane bezpośrednio: `hl run main.hl`)
`pcapstat`, `zipbomb-check`, `hashverify`

## cybersec — jedno polecenie dla całej paczki

`wrapper/cybersec.h#` buduje launcher `cybersec` (patrz też dokumentacja na stronie
HackerOS Website: `cybersecurity-tools`).

```sh
cybersec                       # panel: ile narzędzi zainstalowano
cybersec list --cat=crypto     # lista według kategorii
cybersec hashkit hash sha256 abc   # uruchom dowolne narzędzie (kod wyjścia jest przekazywany)
cybersec audit quick           # sysharden + sshaudit + userguard + fwcheck
cybersec audit host --report=audit.txt
cybersec audit web --url=https://example.com
cybersec doctor                # czego brakuje (narzędzia i polecenia systemowe)
cybersec docs                  # interaktywna dokumentacja (TUI): cybersec docs audit | --list | --text <temat> | --all
cybersec completion bash       # autouzupełnianie
```

Kody wyjścia audytu: `0` wszystko OK, `1` ostrzeżenia, `2` błędy (`--fail-on=fail` ignoruje ostrzeżenia).

## Budowanie

Cała paczka (`pack.tar.gz`) — tak samo jak w CI (`.github/workflows/build.yml`):

```sh
cp -a /ścieżka/do/HackerScript/libs ./libs   # std dla `get <std:...>`
bash scripts/ci/build-pack.sh                # -> pack.tar.gz, pack.tar.gz.sha256
ONLY="hashkit cybersec" bash scripts/ci/build-pack.sh   # tylko wybrane
```

`cybersec` jest budowany przez `bit` (`wrapper/Bit.hk`) i wlinkowuje bibliotekę
`docs/` (przeglądarka dokumentacji w H#) razem z biblioteką **bit.io tui**
(pobieraną przez `bit`, wersja przypięta w `docs/Bit.lock`).
Strony dokumentacji to `docs/pages/*.txt`; po zmianie uruchom
`python3 docs/tools/gen_pages.py`.

Pojedyncze kroki:


```sh
bit build            # cały workspace H# (patrz Bit.hk)
```

Dla narzędzi HackerScript (`libs/` musi leżeć w którymś katalogu nadrzędnym), w katalogu danego narzędzia:

```sh
hackerc build cmd/main.hcs -o build/
cd build && cargo build --release
```

Dla narzędzi Hacker Lang:

```sh
hl run source-code/pcapstat/main.hl
```
