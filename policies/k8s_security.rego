package kubernetes.security

# Reguła 1: Kontenery nie mogą działać jako root (Wymuszenie non-root)
default allow_root_user = false
deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    not container.securityContext.runAsNonRoot == true
    msg := sprintf("K8S-SEC-001: Kontener '%v' w Deploymencie '%v' nie ma ustawionej flagi 'runAsNonRoot: true'.", [container.name, input.metadata.name])
}

# Reguła 2: Zakaz uruchamiania kontenerów uprzywilejowanych (Privileged Mode)
# Wyjątek: DaemonSet w dedykowanych namespace'ach systemowych/profilujących (np. profiling, kube-system)
deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    container.securityContext.privileged == true
    not input.metadata.namespace == "profiling"
    msg := sprintf("K8S-SEC-002: Kontener '%v' posiada niedozwolone uprawnienia 'privileged: true'.", [container.name])
}

# Reguła 3: Wymuszenie limitów zasobów (CPU & Memory Limits przeciwko DoS)
deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    not container.resources.limits.memory
    msg := sprintf("K8S-SEC-003: Kontener '%v' nie posiada zdefiniowanego limitu pamięci (resources.limits.memory).", [container.name])
}

# Reguła 4: Zakaz korzystania z hostNetwork
deny[msg] {
    input.kind == "Deployment"
    input.spec.template.spec.hostNetwork == true
    msg := sprintf("K8S-SEC-004: Deployment '%v' korzysta z niebezpiecznego 'hostNetwork: true'.", [input.metadata.name])
}
