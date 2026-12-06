param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[0-9a-fA-F-]{36}$')]
    [string]$TenantId,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[0-9a-fA-F-]{36}$')]
    [string]$ClientId,

    [Parameter(Mandatory = $true)]
    [string]$UserPrincipalName,

    [string]$VaultAddress = 'https://localhost:8200',

    [Parameter(Mandatory = $true)]
    [string]$CaCertificate
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command vault -ErrorAction SilentlyContinue)) {
    throw 'Install the Vault CLI and make sure "vault" is on PATH.'
}
if (-not (Get-Command kubectl -ErrorAction SilentlyContinue)) {
    throw 'Install kubectl and make sure "kubectl" is on PATH.'
}

$caPath = (Resolve-Path -LiteralPath $CaCertificate).Path
$env:VAULT_ADDR = $VaultAddress
$env:VAULT_CACERT = $caPath

$rootTokenSecure = Read-Host 'Initial Vault root token (hidden input)' -AsSecureString
$rootTokenPtr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($rootTokenSecure)
$rootToken = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($rootTokenPtr)
$clientSecretFile = [IO.Path]::GetTempFileName()
$clientSecretSecure = $null
$clientSecretPtr = [IntPtr]::Zero
$clientSecret = $null

function Invoke-VaultCli {
    param([string[]]$Arguments)

    & vault @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Vault command failed: vault $($Arguments[0]) $($Arguments[1])"
    }
}

try {
    $env:VAULT_TOKEN = $rootToken
    Invoke-VaultCli @('status')

    $clientSecretSecure = Read-Host 'Entra application client secret (hidden input)' -AsSecureString
    $clientSecretPtr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($clientSecretSecure)
    $clientSecret = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($clientSecretPtr)
    [IO.File]::WriteAllText($clientSecretFile, $clientSecret, [Text.UTF8Encoding]::new($false))

    $authMethodsJson = & vault auth list -format=json
    if ($LASTEXITCODE -ne 0) {
        throw 'Could not list Vault authentication methods.'
    }
    $authMethods = $authMethodsJson | ConvertFrom-Json
    if ($authMethods.PSObject.Properties.Name -notcontains 'oidc/') {
        Invoke-VaultCli @('auth', 'enable', 'oidc')
    }

    $policy = @'
path "secret/metadata" {
  capabilities = ["list"]
}
path "secret/metadata/*" {
  capabilities = ["list"]
}
path "secret/data/backend-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/backend-runtime-secrets" {
  capabilities = ["read", "list"]
}
path "secret/data/keycloak-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/keycloak-runtime-secrets" {
  capabilities = ["read", "list"]
}
path "secret/data/grafana-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/grafana-runtime-secrets" {
  capabilities = ["read", "list"]
}
'@
    $policyFile = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($policyFile, $policy, [Text.UTF8Encoding]::new($false))
        Invoke-VaultCli @('policy', 'write', 'app-secrets', $policyFile)
    }
    finally {
        Remove-Item -LiteralPath $policyFile -Force -ErrorAction SilentlyContinue
    }

    $claimsJson = @{ preferred_username = $UserPrincipalName } | ConvertTo-Json -Compress
    $discoveryUrl = "https://login.microsoftonline.com/$TenantId/v2.0"
    Invoke-VaultCli @(
        'write', 'auth/oidc/config',
        "oidc_discovery_url=$discoveryUrl",
        "oidc_client_id=$ClientId",
        "oidc_client_secret=@$clientSecretFile",
        'default_role=entra-user'
    )
    Invoke-VaultCli @(
        'write', 'auth/oidc/role/entra-user',
        'role_type=oidc',
        'user_claim=preferred_username',
        'oidc_scopes=profile,email',
        'allowed_redirect_uris=http://localhost:8250/oidc/callback',
        'allowed_redirect_uris=https://localhost:8200/ui/vault/auth/oidc/oidc/callback',
        "bound_audiences=$ClientId",
        "bound_claims=$claimsJson",
        'token_policies=app-secrets',
        'ttl=1h'
    )

    Write-Host ''
    Write-Host 'Vault Entra OIDC is configured for the specified user.'
    Write-Host 'Log in at https://localhost:8200/ui using the OIDC method and role entra-user.'
    Write-Host 'The role can read and update the application runtime secret paths only.'
}
finally {
    if ($clientSecretPtr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($clientSecretPtr)
    }
    if ($rootTokenPtr -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($rootTokenPtr)
    }
    if ($rootTokenSecure) {
        $rootTokenSecure.Dispose()
    }
    if ($clientSecretSecure) {
        $clientSecretSecure.Dispose()
    }
    $env:VAULT_TOKEN = $null
    Remove-Item -LiteralPath $clientSecretFile -Force -ErrorAction SilentlyContinue
    $rootToken = $null
    $clientSecret = $null
}
