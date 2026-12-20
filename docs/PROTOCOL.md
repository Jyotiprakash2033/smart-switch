# Smart Switch Packet Protocol

## 1. Packet Format

Each incoming packet consists of two 32-bit header words followed
by its payload.

### Header Word 0

| Bits | Field | Description |
|---|---|---|
| 31:24 | SOP | Start-of-Packet marker, 0xAA |
| 23:16 | Destination | Requested output port |
| 15:8 | Source | Source identifier |
| 7:0 | QoS | Quality-of-Service value |

### Header Word 1

A 32-bit unsigned payload length expressed in bytes.

### Payload

Payload data is carried using 32-bit words.

The number of payload words is the payload length divided by four,
rounded upward.

## 2. Conventional QoS Classes

| Value | Class |
|---|---|
| 0x00 | Background |
| 0x01 | Data |
| 0x02 | Video |
| 0x03 | Voice |

QoS values influence adaptive scheduling priority but do not
guarantee strict-priority service.

## 3. Example Packet

A six-byte voice packet from source 1 to destination 2:

| Word | Value |
|---|---|
| Header | 0xAA020103 |
| Length | 0x00000006 |
| Payload Word 0 | 0x12345678 |
| Payload Word 1 | 0x0000ABCD |

The final payload word contains two valid least-significant bytes.

## 4. Egress Interface

Packet headers are consumed by the parser.

The output interface provides payload words together with:

- Source identifier.
- QoS value.
- First-word indicator.
- Last-word indicator.
- Byte-valid mask.

For the example six-byte packet:

| Word | First | Last | Keep |
|---|---|---|---|
| Payload 0 | 1 | 0 | 1111 |
| Payload 1 | 0 | 1 | 0011 |

## 5. Valid/Ready Handshake

A transfer occurs on a rising clock edge when both valid and ready
are asserted.

If valid is asserted while ready is deasserted, the sender must
retain the current data word until acceptance.

## 6. Error Handling

- Invalid destination addresses cause the declared payload to be drained.
- Zero-length packets are discarded.
- Non-SOP words encountered while idle are ignored.

The protocol does not currently implement a checksum, packet timeout,
authentication, or recovery from an incorrect declared payload length.

The source field is supplied by the sender and is not authenticated.
