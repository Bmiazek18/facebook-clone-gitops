package kubernetes.security

workload_kinds := {"Deployment", "StatefulSet", "DaemonSet"}

is_run_as_non_root(container) {
    container.securityContext.runAsNonRoot == true
}

is_run_as_non_root(container) {
    input.spec.template.spec.securityContext.runAsNonRoot == true
    not container.securityContext.runAsNonRoot == false
}

# Rule 1: Containers must not run as root (enforce runAsNonRoot at pod or container level)
deny[msg] {
    workload_kinds[input.kind]
    container := input.spec.template.spec.containers[_]
    not is_run_as_non_root(container)
    msg := sprintf("K8S-SEC-001: Container '%v' in %v '%v' must set 'runAsNonRoot: true'.", [container.name, input.kind, input.metadata.name])
}

# Rule 2: Disallow privileged containers
# Exception: workloads in dedicated profiling/system namespaces (e.g. profiling)
deny[msg] {
    workload_kinds[input.kind]
    container := input.spec.template.spec.containers[_]
    container.securityContext.privileged == true
    not input.metadata.namespace == "profiling"
    msg := sprintf("K8S-SEC-002: Container '%v' in %v '%v' has disallowed 'privileged: true' security context.", [container.name, input.kind, input.metadata.name])
}

# Rule 3: Enforce container memory limits (DoS protection)
deny[msg] {
    workload_kinds[input.kind]
    container := input.spec.template.spec.containers[_]
    not container.resources.limits.memory
    msg := sprintf("K8S-SEC-003: Container '%v' in %v '%v' does not define a memory limit (resources.limits.memory).", [container.name, input.kind, input.metadata.name])
}

# Rule 4: Disallow hostNetwork on workloads
deny[msg] {
    workload_kinds[input.kind]
    input.spec.template.spec.hostNetwork == true
    msg := sprintf("K8S-SEC-004: %v '%v' uses unsafe 'hostNetwork: true'.", [input.kind, input.metadata.name])
}
