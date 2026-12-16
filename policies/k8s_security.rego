package kubernetes.security

# Rule 1: Containers must not run as root (enforce runAsNonRoot)
default allow_root_user = false

deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    not container.securityContext.runAsNonRoot == true
    msg := sprintf("K8S-SEC-001: Container '%v' in Deployment '%v' must set 'runAsNonRoot: true'.", [container.name, input.metadata.name])
}

# Rule 2: Disallow privileged containers
# Exception: DaemonSets/containers in dedicated profiling/system namespaces (e.g. profiling)
deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    container.securityContext.privileged == true
    not input.metadata.namespace == "profiling"
    msg := sprintf("K8S-SEC-002: Container '%v' has disallowed 'privileged: true' security context.", [container.name])
}

# Rule 3: Enforce container memory limits (DoS protection)
deny[msg] {
    input.kind == "Deployment"
    container := input.spec.template.spec.containers[_]
    not container.resources.limits.memory
    msg := sprintf("K8S-SEC-003: Container '%v' does not define a memory limit (resources.limits.memory).", [container.name])
}

# Rule 4: Disallow hostNetwork on Deployments
deny[msg] {
    input.kind == "Deployment"
    input.spec.template.spec.hostNetwork == true
    msg := sprintf("K8S-SEC-004: Deployment '%v' uses unsafe 'hostNetwork: true'.", [input.metadata.name])
}
