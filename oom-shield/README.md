# eBPF OOM-Shield & TCP Zero-Window Backpressure Engine

Silnik ochrony przed OOM-Killerem jądra Linuksa dla serwisów Machine Learning i AI (`recommend-service` z PyTorch, MMoE, wektory Qdrant).

## Problem
Modele rekomendacji pod obciążeniem (duże batche tensorów PyTorcha) gwałtownie zużywają pamięć RAM. Zanim zadziała Kubernetes HPA, poziom wolnych stron jądra spada poniżej `WMARK_MIN` i proces wchodzi w stan **Direct Reclaim** (`tracepoint:vmscan/mm_vmscan_direct_reclaim_begin`). Brama API nadal tłoczy nowe zapytania, co prowadzi do uśmiercenia procesu przez OOM-Killera (`kill -9`, exit code 137) i przestoju (downtime 30-60s na ponowne ładowanie wag modelu).

## Rozwiązanie eBPF
1. **Sensor jądra:** Program eBPF przechwytuje `mm_vmscan_direct_reclaim_begin` w czasie < 2 µs.
2. **Aktywator sieciowy (RFC 793):** Program eBPF TC na interfejsie sieciowym podmienia rozmiar okna w nagłówku TCP na **0** (`TCP Window Size = 0`).
3. **Zatrzymanie transmisji na kablu:** Brama wejściowa wstrzymuje nadawanie nowych bajtów (Zero-Window Probing) bez dropowania pakietów i bez zrywania połączeń.
4. **Autorecovery:** Gdy batch PyTorcha dobiega końca i pamięć zostaje zwolniona (`mm_vmscan_direct_reclaim_end`), eBPF przywraca okno TCP do `65535`.

## Architektura Crate'ów
```text
infra/oom-shield/
├── oom-shield-common/    # Współdzielone struktury binarne C-ABI (#![no_std])
├── oom-shield-ebpf/      # KOD WYKONYWANY W JĄDRZE LINUKSA (#![no_std])
│   └── src/main.rs       # Tracepointy vmscan oraz TC classifier
├── oom-shield/           # Monitor, symulator i demon przestrzeni użytkownika
└── xtask/                # Kompilacja binarnego bajtkodu eBPF (bpfel-unknown-none)
```

## Szybkie uruchomienie
```bash
# Uruchomienie testów jednostkowych
make test-oom-shield

# Uruchomienie symulacji ataku i ochrony przed OOM
make demo-oom-shield
```
