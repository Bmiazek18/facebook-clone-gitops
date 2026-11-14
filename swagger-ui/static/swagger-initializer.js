window.onload = function () {
  window.ui = SwaggerUIBundle({
    urls: [
      { url: './specs/openapi.prod.yaml', name: 'Production API' },
      { url: './specs/openapi.staging.yaml', name: 'Staging API' },
      { url: './specs/openapi.dev.yaml', name: 'Local Dev API' },
    ],
    'urls.primaryName': 'Production API',
    dom_id: '#swagger-ui',
    deepLinking: true,
    presets: [
      SwaggerUIBundle.presets.apis,
      SwaggerUIStandalonePreset,
    ],
    plugins: [
      SwaggerUIBundle.plugins.DownloadUrl,
    ],
    layout: 'StandaloneLayout',
    // Production hardening: "Try it out" is strictly disabled to prevent untracked requests from docs
    supportedSubmitMethods: [],
    persistAuthorization: false,
    displayRequestDuration: true,
    docExpansion: 'list',
    filter: true,
    showExtensions: true,
    showCommonExtensions: true,
  })
}
