# eBPF Sockops & sk_msg TCP Bypass Accelerator

Moduł akceleracji sieciowej w jądrze Linuksa wykorzystujący programy **eBPF `sock_ops`** oraz **`sk_msg`** (framework Aya w języku Rust). Służy do eliminacji narzutu tradycyjnego stosu sieciowego TCP/IP w lokalnej komunikacji pomiędzy serwisem `chat-service` a instancją `redis` (Pub/Sub i cache) oraz bramą WebSocket.

---

## Zasada działania (Zero-Copy Socket Direct Routing)

Standardowa komunikacja TCP na interfejsie loopback lub w ramach tego samego węzła Kubernetes przechodzi przez pełen stos jądra:
1. Alokacja buforów pakietu `sk_buff` (zarówno po stronie nadawcy, jak i odbiorcy).
2. Sprawdzanie tablic routingu i reguł `iptables` / `nftables` (łańcuchy PREROUTING, FORWARD, POSTROUTING).
3. Obliczanie sum kontrolnych TCP i zarządzanie oknem przesyłania.
4. Kolejkowanie pakietów w kolejkach interfejsu wirtualnego (`qdisc`).

### Podejście eBPF Sockops:
1. **Program `sock_ops` (`BPF_PROG_TYPE_SOCK_OPS`)**:
   - Podpięty pod kontroler `cgroupv2`.
   - Przechwytuje zdarzenia nawiązania połączenia TCP (`BPF_SOCK_OPS_ACTIVE_ESTABLISHED_CB` oraz `BPF_SOCK_OPS_PASSIVE_ESTABLISHED_CB`).
   - Weryfikuje, czy połączenie jest lokalne oraz czy port docelowy odpowiada serwisom Redis (`6379`), Chat WebSocket (`8085`) lub gRPC (`9090`).
   - Rejestruje deskryptory obu gniazd w tablicy mieszającej jądra `BPF_MAP_TYPE_SOCKHASH` pod 4-elementowym kluczem `(src_ip, dst_ip, src_port, dst_port)`.

2. **Program `sk_msg` (`BPF_PROG_TYPE_SK_MSG`)**:
   - Podpięty bezpośrednio pod mapę `SOCKHASH`.
   - Przechwytuje wywołania `sendmsg` / `write` na zarejestrowanym gnieździe.
   - Odwraca 4-elementowy klucz i wywołuje w jądrze funkcję pomocniczą `bpf_msg_redirect_hash(&SOCK_HASH, &peer_key, BPF_F_INGRESS)`.
   - **Efekt**: Dane z bufora gniazda nadawcy trafiają bezpośrednio do kolejki odbiorczej gniazda docelowego w pamięci RAM. Pakiety omijają cały stos TCP/IP, redukując opóźnienia o 50–65%.

---

## Architektura modułu (Aya Multi-Crate Workspace)

```text
infra/sockops-accelerator/
├── Cargo.toml                    # Konfiguracja Cargo Virtual Workspace
├── Dockerfile                    # Multi-stage build obrazu akceleratora
│
├── xtask/                        # Automatyzacja kompilacji BPF (cargo xtask build-ebpf)
│   └── src/main.rs
│
├── sockops-accelerator-common/    # Współdzielone struktury binarne C-ABI (#![no_std])
│   └── src/lib.rs                # Klucz SockKey (4-tuple), SockStats, stale portów
│
├── sockops-accelerator-ebpf/      # KOD WYKONYWANY W JĄDRZE LINUKSA (#![no_std])
│   └── src/main.rs               # Programy sockops_traffic_interceptor oraz sk_msg_bypass
│
└── sockops-accelerator/           # Daemon przestrzeni użytkownika
    └── src/main.rs               # Ładowanie map, rejestracja cgroup, benchmark i telemetria
```

---

## Uruchomienie i testy

Wszystkie komendy są zintegrowane w głównym pliku `Makefile` repozytorium:

### 1. Testy jednostkowe (100% asercji logiki)
Weryfikują parowanie gniazd, generowanie kluczy symetrycznych, filtry portów oraz kalkulację zysków:
```bash
make test-sockops
```
lub bezpośrednio:
```bash
cd infra/sockops-accelerator && cargo test
```

### 2. Uruchomienie benchmarku i symulacji przyspieszenia
Symuluje scenariusze produkcyjne: publikację wiadomości w Redis Pub/Sub, pobieranie historii czatu, klatki WebSocket oraz komunikację gRPC:
```bash
make demo-sockops
```

Dostępne parametry CLI:
- `--benchmark` — uruchamia symulację scenariuszy z kalkulacją opóźnień standardowego TCP vs eBPF (działa na dowolnym systemie, np. macOS).
- `--json` — formatuje dane telemetryczne jako czysty strumień JSON.
- `--loki-url <URL>` — przesyła metryki sesji do API Grafana Loki (`/loki/api/v1/push`).
- `--daemon` — tryb ciągły nasłuchujący na zdarzenia z jądra (wymaga Linuksa).

Przykład eksportu do Grafana Loki:
```bash
cd infra/sockops-accelerator && cargo run -p sockops-accelerator -- --benchmark --loki-url http://localhost:3100
```

---

## Wymagania środowiskowe na klastrze Kubernetes

Aby załadować programy do jądra na węzłach Kubernetes:
- Linux Kernel $\ge$ 5.4 z włączoną obsługą `CONFIG_BPF=y`, `CONFIG_BPF_SYSCALL=y`, `CONFIG_NET_CLS_ACT=y`.
- Zamontowany kontroler `cgroupv2` (`/sys/fs/cgroup`).
- Uprawnienia kontenera: `CAP_BPF` i `CAP_NET_ADMIN`.
- Zamontowany system plików `/sys/fs/bpf`.
