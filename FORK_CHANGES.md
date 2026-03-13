# Telegraf Fork Changes - CE-135 OPC UA ExtensionObject Decoding

This document tracks all changes made in this fork of [influxdata/telegraf](https://github.com/influxdata/telegraf) to support **dynamic decoding of OPC UA ExtensionObjects**.

## Overview

This fork adds the capability to decode OPC UA `ExtensionObject` types dynamically at runtime. In standard Telegraf, ExtensionObjects are returned as raw byte arrays, making them difficult to work with. This fork decodes them into structured data using the OPC UA server's type definitions.

## Branch Information

- **Branch**: `opcua-extensionobject-debug`
- **Base Version**: Telegraf v1.30.3 (`fd4af8866`)
- **Upstream**: https://github.com/influxdata/telegraf.git

## Commits

| Commit | Description |
|--------|-------------|
| `7898d0ecd` | Initial prototype for ExtensionObject decoding |
| `6dfcdbffd` | Point telegraf fork to gopcua fork with decoding support |
| `46d3ea496` | Use local opcua repository for development |
| `96d0eb5c0` | Test and refinement of decoding logic |

## Changed Files

### 1. `plugins/common/opcua/input/input_client.go`

**Purpose**: Core OPC UA input client that processes node values.

**Changes**:

#### New Imports
```go
import (
    "encoding/base64"
    "encoding/json"
    gopcua "github.com/gopcua/opcua"
)
```

#### Modified `UpdateNodeValue()` function (line ~394)
Added logic to dynamically decode ExtensionObjects when they are received:

```go
switch v := o.LastReceivedData[nodeIdx].Value.(type) {
case *ua.ExtensionObject:
    if _, ok := v.Value.([]byte); ok && v.TypeID != nil && v.TypeID.NodeID != nil {
        if decoded, err := gopcua.DecodeExtensionObjectDynamically(context.Background(), o.Client, v); err == nil {
            o.LastReceivedData[nodeIdx].Value = decoded
        }
    }
case ua.ExtensionObject:
    if _, ok := v.Value.([]byte); ok && v.TypeID != nil && v.TypeID.NodeID != nil {
        vv := v
        if decoded, err := gopcua.DecodeExtensionObjectDynamically(context.Background(), o.Client, &vv); err == nil {
            o.LastReceivedData[nodeIdx].Value = decoded
        }
    }
}
```

#### New `extensionObjectToJSON()` function (line ~438)
Helper function to convert ExtensionObjects to JSON format:

```go
func extensionObjectToJSON(eo *ua.ExtensionObject) string
```

This function:
- Handles nil ExtensionObjects gracefully
- Outputs TypeID and EncodingMask
- Base64 encodes raw byte bodies
- Formats known value types as strings

#### Modified `MetricForNode()` function (line ~465)
Updated to handle different value types when creating metrics:

```go
switch v := val.(type) {
case *ua.ExtensionObject:
    fields[nmm.Tag.FieldName] = extensionObjectToJSON(v)
case ua.ExtensionObject:
    fields[nmm.Tag.FieldName] = extensionObjectToJSON(&v)
case map[string]any:
    js, err := json.Marshal(v)
    if err != nil {
        fields[nmm.Tag.FieldName] = fmt.Sprintf("%v", v)
    } else {
        fields[nmm.Tag.FieldName] = string(js)
    }
default:
    fields[nmm.Tag.FieldName] = val
}
```

### 2. `plugins/inputs/opcua_listener/subscribe_client.go`

**Purpose**: OPC UA subscription client for receiving data change notifications.

**Changes**: Minor formatting cleanup (removed extra newline).

### 3. `go.mod`

**Purpose**: Go module dependencies.

**Changes**:

- Upgraded Go version from `1.22` to `1.23`
- Added local replace directive to use forked gopcua library:
  ```go
  replace github.com/gopcua/opcua => ../opcua
  ```
- Updated various golang.org/x dependencies to newer versions

### 4. `dockerfile` (New File)

**Purpose**: Docker image for testing the patched telegraf binary in a containerized environment.

```dockerfile
FROM alpine:3.20
RUN apk add --no-cache ca-certificates
COPY telegraf /usr/bin/telegraf
ENTRYPOINT ["/usr/bin/telegraf"]
```

Note: Requires a pre-built Linux executable named `telegraf` in the same directory. See [Building](#building) section for instructions.

## Dependencies

This fork requires a **modified version of gopcua** that includes the `DecodeExtensionObjectDynamically` function. The gopcua fork should be located at `../opcua` relative to the telegraf directory.

### Required gopcua Function

```go
func DecodeExtensionObjectDynamically(ctx context.Context, client *Client, eo *ua.ExtensionObject) (interface{}, error)
```

This function:
1. Reads the type definition from the OPC UA server using the TypeID
2. Decodes the raw bytes according to the type structure
3. Returns a `map[string]any` with named fields

## Building

### Prerequisites

Ensure the patched gopcua library is available. The `go.mod` contains a replace directive that points to a local path:

```go
replace github.com/gopcua/opcua => ../opcua
```

Clone the gopcua fork to `../opcua` (sibling directory to telegraf) before building.

### Build Steps

**Step 1: Build the Linux executable**

The Docker image requires a pre-built Linux binary. Build it with:

```bash
GOOS=linux GOARCH=amd64 go build -o telegraf ./cmd/telegraf
```

**Step 2: Build the Docker image**

Once the Linux executable exists, build the Docker image:

```bash
docker build -t telegraf-patched .
```

**Step 3: Deploy with Docker Compose**

The `docker-compose.yml` for deploying telegraf with the OPC UA configuration is maintained in a **separate GitLab repository**. Refer to that repo for deployment instructions.

## How It Works

1. When Telegraf receives an OPC UA value that is an `ExtensionObject`, it checks if the value is raw bytes
2. If so, it calls `DecodeExtensionObjectDynamically` which:
   - Fetches the type definition from the server using `TypeID.NodeID`
   - Parses the structure definition
   - Decodes each field from the byte array
3. The decoded value (as `map[string]any`) replaces the raw ExtensionObject
4. When creating metrics, decoded maps are JSON-serialized for output

## Limitations

- Requires the OPC UA server to expose type definitions via DataTypeDefinition attribute
- Nested ExtensionObjects are not recursively decoded (yet)
- Error handling during decoding falls back to raw representation
