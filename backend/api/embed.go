package api

import _ "embed"

// OpenAPISpec contains the embedded OpenAPI 3.1 specification for the Splode.io backend.
//
//go:embed openapi.yaml
var OpenAPISpec []byte
