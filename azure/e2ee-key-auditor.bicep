@description('Azure region for the Key Transparency Auditor')
param location string = resourceGroup().location

@description('Container Apps Environment resource ID')
param containerAppsEnvironmentId string

@description('Azure Container Registry image for e2ee-key-auditor')
param image string

@description('Public URL of e2ee-key-service (AKD directory)')
param ktDirectoryUrl string

@description('Allowed CORS origins (comma-separated)')
param allowedOrigins string

@description('Trusted initial AKD epoch')
param trustedInitialEpoch string

@description('Trusted initial AKD root hash (64 hex chars)')
param trustedInitialRootHash string

@description('Trusted initial AKD VRF public key (64 hex chars)')
param trustedInitialVrfPublicKey string

@secure()
@description('Ed25519 signing seed hex (32 bytes / 64 hex chars), stored in Azure Container App secret')
param auditorSigningKeyHex string

@description('Azure Files storage mount name configured in the Container Apps Environment')
param storageMountName string = 'kt-auditor-data'

resource auditorApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'e2ee-key-auditor'
  location: location
  properties: {
    managedEnvironmentId: containerAppsEnvironmentId
    configuration: {
      ingress: {
        external: true
        targetPort: 8092
        transport: 'http'
      }
      secrets: [
        {
          name: 'kt-auditor-signing-key'
          value: auditorSigningKeyHex
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'e2ee-key-auditor'
          image: image
          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
          env: [
            { name: 'PORT', value: '8092' }
            { name: 'KT_AUDITOR_DATA_DIR', value: '/data' }
            { name: 'KT_DIRECTORY_URL', value: ktDirectoryUrl }
            { name: 'KT_AUDITOR_ALLOWED_ORIGIN', value: allowedOrigins }
            { name: 'KT_TRUSTED_INITIAL_EPOCH', value: trustedInitialEpoch }
            { name: 'KT_TRUSTED_INITIAL_ROOT_HASH', value: trustedInitialRootHash }
            { name: 'KT_TRUSTED_INITIAL_VRF_PUBLIC_KEY', value: trustedInitialVrfPublicKey }
            { name: 'KT_AUDITOR_SIGNING_KEY_HEX', secretRef: 'kt-auditor-signing-key' }
          ]
          volumeMounts: [
            {
              volumeName: 'auditor-data'
              mountPath: '/data'
            }
          ]
          probes: [
            {
              type: 'Liveness'
              httpGet: {
                path: '/healthz'
                port: 8092
              }
              periodSeconds: 15
            }
            {
              type: 'Readiness'
              httpGet: {
                path: '/readyz'
                port: 8092
              }
              periodSeconds: 10
            }
          ]
        }
      ]
      volumes: [
        {
          name: 'auditor-data'
          storageType: 'AzureFile'
          storageName: storageMountName
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 1
      }
    }
  }
}

output auditorFqdn string = auditorApp.properties.configuration.ingress.fqdn
