## 1. Quy định cấu trúc khung tin
- 4 byte length + 1 byte message type + payload. Trong đó 5 byte là header tức length = 1 byte message type + payload.
- Quy ước thứ tự byte sử dụng Big-Edian cho cả backend và frontend
- Max_Frame_Size là 1MB
- Min_Frame_size là 1
## 2. Bảng mã lệnh
Quy ước chiều truyền:
- **`C -> S`**: Client gửi yêu cầu lên Server.
- **`S -> C`**: Server phản hồi riêng cho 1 Client (Unicast).
- **`S -> Broadcast`**: Server phát đồng thời cho nhiều Client (toàn Sảnh chờ hoặc các thành viên + Khán giả trong một Phòng/Trận đấu).

Quy ước phân luồng dữ liệu:
- **Luồng điều khiển & trạng thái**: Toàn bộ mã lệnh sử dụng Payload **JSON (UTF-8)**, trừ `0x0B`.
- **Luồng truyền hình ảnh nhị phân**: Mã lệnh `0x0B` (`IMAGE_CHUNK_DATA`) sử dụng Payload **Raw Binary** chia đoạn cố định `CHUNK_SIZE = 32,768 bytes` (32 KB), có kiểm tra toàn vẹn từng đoạn (CRC32) và toàn ảnh (SHA-256).

| Mã Hex | Tên định danh | Chiều truyền | Định dạng Payload | Mô tả nghiệp vụ |
| :---: | :--- | :---: | :---: | :--- |
| `0x01` | `LOGIN_REQ` | `C -> S` | JSON | Client đăng nhập bằng `nickname` và chọn vai trò (`PLAYER` / `SPECTATOR`). |
| `0x02` | `LOGIN_RES` | `S -> C` | JSON | Server trả kết quả đăng nhập, cấp `playerId` (session ID) và giờ chuẩn Server. |
| `0x03` | `ERROR_RES` | `S -> C` | JSON | Server báo lỗi nghiệp vụ hoặc lỗi giao thức (trùng nickname, mời người đang bận, packet lỗi...). |
| `0x04` | `PLAYER_LIST_SYNC` | `S -> Broadcast` / `S -> C` | JSON | Đồng bộ danh sách người chơi ở sảnh chờ kèm trạng thái (`IDLE`, `INVITING`, `IN_MATCH`) để tránh mời trùng. |
| `0x05` | `INVITE_REQ` | `C -> S` | JSON | Người chơi A gửi yêu cầu thách đấu tới người chơi B. |
| `0x06` | `INVITE_NOTIFY` | `S -> C` | JSON | Server chuyển lời mời thách đấu (kèm `inviteId`) tới người chơi B. |
| `0x07` | `INVITE_REPLY` | `C -> S` | JSON | Người chơi B phản hồi chấp nhận hoặc từ chối lời mời `inviteId`. |
| `0x08` | `ROOM_JOINED` | `S -> Broadcast` | JSON | Server thông báo đã ghép cặp thành công vào phòng đấu cho cả 2 người chơi. |
| `0x09` | `GAME_START` | `S -> Broadcast` | JSON | Server phát lệnh bắt đầu trận đấu, gửi thông số lưới ghép, thời lượng và metadata ảnh (tổng byte, `chunkSize`, `totalChunks`, SHA-256). |
| `0x0A` | `IMAGE_CHUNK_REQ` | `C -> S` | JSON | Client (người chơi hoặc khán giả) yêu cầu tải chunk ảnh theo `chunkIndex` (hoặc xin gửi lại chunk bị lỗi CRC32). |
| `0x0B` | `IMAGE_CHUNK_DATA` | `S -> C` | **Raw Binary** | Server trả về phân đoạn dữ liệu nhị phân của ảnh kèm `chunkIndex` và mã kiểm tra toàn vẹn `crc32`. |
| `0x0C` | `PIECE_MOVE` | `C -> S` | JSON | Người chơi gửi thao tác kéo hoặc thả một mảnh ghép (tọa độ chuẩn hóa `0.0–1.0`). |
| `0x0D` | `PIECE_MOVE_BROADCAST` | `S -> Broadcast` | JSON | Server phát chuyển động mảnh ghép sang đối thủ và khán giả trong trận. |
| `0x0E` | `PIECE_LOCKED` | `S -> Broadcast` | JSON | Server xác thực mảnh ghép đã khớp đúng vị trí và phát thông báo khóa mảnh + tiến độ cho cả phòng & khán giả. |
| `0x0F` | `BOARD_STATE_SYNC` | `S -> C` | JSON | Server gửi toàn bộ ảnh chụp trạng thái 2 bàn đấu (dùng khi khán giả mới vào hoặc người chơi kết nối lại). |
| `0x10` | `MATCH_LIST_SYNC` | `S -> Broadcast` / `S -> C` | JSON | Đồng bộ danh sách các trận đấu đang diễn ra để khán giả lựa chọn theo dõi. |
| `0x11` | `SPECTATOR_JOIN_REQ` | `C -> S` | JSON | Khán giả gửi yêu cầu vào xem trực tiếp một trận đấu theo `matchId`. |
| `0x12` | `SPECTATOR_JOIN_RES` | `S -> C` | JSON | Server xác nhận vào xem, trả kèm `imageInfo` (để khán giả tải ảnh) và `boardState` hiện tại của 2 người chơi. |
| `0x13` | `GAME_OVER` | `S -> Broadcast` | JSON | Server thông báo kết thúc trận đấu, kết quả Thắng/Thua/Hòa, lý do kết thúc và thống kê 2 bên. |
| `0x14` | `PING` | `C -> S` / `S -> C` | JSON | Gói tin duy trì kết nối (Heartbeat) để phát hiện rớt mạng và đo độ trễ RTT. |
| `0x15` | `PONG` | `S -> C` / `C -> S` | JSON | Gói tin phản hồi lại `PING` ngay khi nhận được. |
| `0x16` | `INVITE_CANCEL_REQ` | `C -> S` | JSON | Người mời hủy lời mời thách đấu đang chờ phản hồi. |
| `0x17` | `INVITE_CANCELLED` | `S -> C` | JSON | Server thông báo lời mời bị hủy, bị từ chối, hết hạn hoặc đối phương mất kết nối. |
| `0x18` | `CLIENT_READY` | `C -> S` | JSON | Client báo đã tải đủ 100% ảnh, kiểm tra toàn vẹn CRC32/SHA-256 và cắt mảnh hoàn tất; Server chỉ kích hoạt tính giờ khi cả 2 người chơi đã sẵn sàng. |

---

## 3. Định nghĩa JSON Schema & Định dạng Nhị phân chi tiết

### 3.1. Quy ước chung
- **Key JSON**: Dùng chuẩn `camelCase` (`matchId`, `playerId`, `chunkIndex`...).
- **Mã hóa chuỗi**: `UTF-8`.
- **Chuẩn thời gian**: Tất cả mốc thời gian đều dùng **`epochMillis` UTC** (số nguyên 64-bit: `long` trong Java, `int` trong Dart, ví dụ `1765632000000`). Thời lượng dùng đơn vị mili-giây (`durationMs`).
- **Tọa độ mảnh ghép**: Chuẩn hóa về khoảng `[0.0, 1.0]` theo chiều rộng/cao khung bàn chơi (`double`) để đồng nhất giữa các độ phân giải màn hình khác nhau. Không hỗ trợ xoay mảnh ghép.
- **Định dạng nhị phân**: Riêng `0x0B IMAGE_CHUNK_DATA` truyền **Raw Bytes** theo bố cục Big-Endian để tránh tăng ~33% dung lượng như Base64.

---

### 3.2. Nhóm Kết nối & Định danh (`0x01` – `0x03`)

#### `0x01` — `LOGIN_REQ` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `nickname` | `string` | Required | Tên hiển thị (gợi ý 3–20 ký tự, không rỗng). |
| `role` | `string` | Required | Vai trò kết nối: `"PLAYER"` hoặc `"SPECTATOR"`. |

```json
{
  "nickname": "nguyen_van_a",
  "role": "PLAYER"
}
```

#### `0x02` — `LOGIN_RES` (`S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `success` | `boolean` | Required | `true` nếu đăng nhập thành công, `false` nếu thất bại. |
| `playerId` | `string` | Optional | ID phiên duy nhất do Server cấp (có khi `success = true`). |
| `nickname` | `string` | Optional | Nickname đã được xác nhận. |
| `role` | `string` | Optional | `"PLAYER"` hoặc `"SPECTATOR"`. |
| `serverTime` | `long` | Required | Thời gian hiện tại trên Server (`epochMillis` UTC). |
| `message` | `string` | Optional | Thông báo bổ sung (nếu có). |

```json
{
  "success": true,
  "playerId": "usr_8f3a12",
  "nickname": "nguyen_van_a",
  "role": "PLAYER",
  "serverTime": 1765632000000,
  "message": "Login successful"
}
```

#### `0x03` — `ERROR_RES` (`S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `code` | `string` | Required | Mã lỗi chuẩn hóa: `NICKNAME_TAKEN`, `INVALID_NICKNAME`, `UNAUTHORIZED`, `TARGET_OFFLINE`, `TARGET_BUSY`, `INVITE_ALREADY_PENDING`, `INVITE_EXPIRED`, `ROOM_NOT_FOUND`, `MATCH_NOT_FOUND`, `INVALID_CHUNK`, `INVALID_PACKET`, `INTERNAL_ERROR`. |
| `message` | `string` | Required | Mô tả lỗi thân thiện để Client hiển thị. |
| `refMessageType` | `int` | Optional | Mã lệnh (`0x01`–`0x15`) đã gây ra lỗi. |
| `timestamp` | `long` | Required | Thời điểm phát sinh lỗi (`epochMillis` UTC). |

```json
{
  "code": "TARGET_BUSY",
  "message": "Người chơi này đang trong trận đấu hoặc có lời mời khác.",
  "refMessageType": 5,
  "timestamp": 1765632005120
}
```

---

### 3.3. Nhóm Sảnh & Lời mời (`0x04` – `0x08`)

#### `0x04` — `PLAYER_LIST_SYNC` (`S -> Broadcast` / `S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `players` | `array<object>` | Required | Danh sách người chơi đang online. |
| `players[].playerId` | `string` | Required | ID người chơi. |
| `players[].nickname` | `string` | Required | Nickname hiển thị. |
| `players[].status` | `string` | Required | Trạng thái: `"IDLE"` (rảnh), `"INVITING"` (đang chờ mời/được mời), `"IN_MATCH"` (đang đấu). |
| `timestamp` | `long` | Required | Thời điểm đồng bộ (`epochMillis` UTC). |

```json
{
  "players": [
    { "playerId": "usr_8f3a12", "nickname": "nguyen_van_a", "status": "IDLE" },
    { "playerId": "usr_9c2b01", "nickname": "tran_thi_b", "status": "IN_MATCH" }
  ],
  "timestamp": 1765632010000
}
```

#### `0x05` — `INVITE_REQ` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `targetPlayerId` | `string` | Required | `playerId` của đối thủ muốn thách đấu. |

```json
{
  "targetPlayerId": "usr_9c2b01"
}
```

#### `0x06` — `INVITE_NOTIFY` (`S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `inviteId` | `string` | Required | Mã lời mời duy nhất để ghép cặp phản hồi và chống trùng. |
| `fromPlayerId` | `string` | Required | `playerId` của người gửi lời mời. |
| `fromNickname` | `string` | Required | Nickname của người gửi lời mời. |
| `expiresAt` | `long` | Required | Thời điểm lời mời hết hạn (`epochMillis` UTC). |

```json
{
  "inviteId": "inv_77410",
  "fromPlayerId": "usr_8f3a12",
  "fromNickname": "nguyen_van_a",
  "expiresAt": 1765632040000
}
```

#### `0x07` — `INVITE_REPLY` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `inviteId` | `string` | Required | Mã lời mời nhận được từ `INVITE_NOTIFY`. |
| `accepted` | `boolean` | Required | `true` = đồng ý đấu, `false` = từ chối. |

```json
{
  "inviteId": "inv_77410",
  "accepted": true
}
```

#### `0x16` — `INVITE_CANCEL_REQ` (`C -> S`)
*(Cần truyền ít nhất `inviteId` hoặc `targetPlayerId`. Chỉ người gửi lời mời mới được phép hủy).*
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `inviteId` | `string` | Optional | Mã lời mời cần hủy (nếu phía Client có lưu). |
| `targetPlayerId` | `string` | Optional | `playerId` của đối thủ đang được mời. |

```json
{
  "targetPlayerId": "usr_9c2b01"
}
```

#### `0x17` — `INVITE_CANCELLED` (`S -> C`)
*(Server gửi để đóng popup chờ / popup nhận thách đấu khi lời mời kết thúc mà không ghép phòng).*
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `inviteId` | `string` | Required | Mã lời mời đã bị hủy/đóng. |
| `fromPlayerId` | `string` | Required | `playerId` người gửi lời mời. |
| `targetPlayerId` | `string` | Required | `playerId` người nhận lời mời. |
| `reason` | `string` | Required | Lý do: `"CANCELLED"`, `"DECLINED"`, `"EXPIRED"`, `"DISCONNECTED"`. |
| `timestamp` | `long` | Required | Thời điểm phát thông báo (`epochMillis` UTC). |

```json
{
  "inviteId": "inv_77410",
  "fromPlayerId": "usr_8f3a12",
  "targetPlayerId": "usr_9c2b01",
  "reason": "CANCELLED",
  "timestamp": 1765632022000
}
```

#### `0x08` — `ROOM_JOINED` (`S -> Broadcast`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `roomId` | `string` | Required | Mã phòng đấu. |
| `matchId` | `string` | Required | Mã trận đấu được khởi tạo. |
| `players` | `array<object>` | Required | Danh sách 2 người chơi trong phòng (`playerId`, `nickname`). |
| `createdAt` | `long` | Required | Thời điểm tạo phòng (`epochMillis` UTC). |

```json
{
  "roomId": "room_101",
  "matchId": "match_20261213_01",
  "players": [
    { "playerId": "usr_8f3a12", "nickname": "nguyen_van_a" },
    { "playerId": "usr_9c2b01", "nickname": "tran_thi_b" }
  ],
  "createdAt": 1765632025000
}
```

---

### 3.4. Nhóm Khởi tạo & Truyền dữ liệu ảnh (`0x09` – `0x0B`, `0x18`)

#### `0x09` — `GAME_START` (`S -> Broadcast`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `imageId` | `string` | Required | Mã ảnh đề bài do Server chọn. |
| `gridRows` | `int` | Required | Số hàng của lưới ghép (vd: `4`). |
| `gridCols` | `int` | Required | Số cột của lưới ghép (vd: `4`). |
| `totalPieces` | `int` | Required | Tổng số mảnh (`gridRows * gridCols`). |
| `shuffledPieceIds` | `array<int>` | Required | Mảng thứ tự xáo trộn mảnh cố định cho phòng (đồng bộ 100% giữa Player A và Player B). |
| `totalBytes` | `long` | Required | Tổng dung lượng file ảnh gốc (bytes). |
| `chunkSize` | `int` | Required | Kích thước tối đa mỗi chunk (mặc định `32768` bytes = 32 KB; Client đọc động theo trường này). |
| `totalChunks` | `int` | Required | Tổng số phân đoạn: `ceil(totalBytes / chunkSize)`. |
| `imageChecksum` | `string` | Required | Mã băm **SHA-256** (chuỗi Hex 64 ký tự) của toàn bộ file ảnh gốc để kiểm tra toàn vẹn sau khi ghép xong. |
| `startTime` | `long` | Required | Thời điểm bắt đầu tính giờ (`epochMillis` UTC); bằng `0` trong pha tải ảnh `LOADING_IMAGE` cho tới khi cả 2 Client gửi `0x18 CLIENT_READY`. |
| `durationMs` | `long` | Required | Thời lượng tối đa của trận đấu (vd: `120000` = 2 phút, `180000` = 3 phút). |

```json
{
  "matchId": "match_20261213_01",
  "imageId": "img_landscape_04",
  "gridRows": 4,
  "gridCols": 4,
  "totalPieces": 16,
  "shuffledPieceIds": [7, 2, 14, 0, 9, 5, 11, 3, 15, 1, 8, 12, 4, 10, 6, 13],
  "totalBytes": 245760,
  "chunkSize": 32768,
  "totalChunks": 8,
  "imageChecksum": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  "startTime": 0,
  "durationMs": 120000
}
```

#### `0x0A` — `IMAGE_CHUNK_REQ` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu cần tải ảnh. |
| `chunkIndex` | `int` | Required | Chỉ số chunk cần tải (`0` đến `totalChunks - 1`). |

```json
{
  "matchId": "match_20261213_01",
  "chunkIndex": 0
}
```

#### `0x0B` — `IMAGE_CHUNK_DATA` (`S -> C`, **Raw Binary Payload**)
Payload của `0x0B` **không phải JSON** mà là mảng byte nhị phân theo thứ tự **Big-Endian**:

```text
+------------------------+------------------------+------------------------------------+
| chunkIndex (4 bytes)   | crc32 (4 bytes)        | rawData (N bytes, 1 <= N <= 32768) |
| Big-Endian int32       | Big-Endian uint32      | Dữ liệu nhị phân thô của ảnh       |
+------------------------+------------------------+------------------------------------+
```

| Phần | Kích thước | Kiểu | Mô tả |
| :--- | :---: | :---: | :--- |
| `chunkIndex` | `4 bytes` | `int32` (BE) | Chỉ số chunk (`0` đến `totalChunks - 1`). |
| `crc32` | `4 bytes` | `uint32` (BE) | Giá trị CRC32 tính trên mảng `rawData` (Java: `java.util.zip.CRC32`; Dart: CRC32 chuẩn IEEE 802.3). |
| `rawData` | `Length - 9` bytes | `byte[]` | Dữ liệu ảnh nhị phân (`<= 32,768` bytes). |

> **Quy trình kiểm tra toàn vẹn phía Client:**
> 1. Tính `CRC32(rawData)` và đối chiếu với 4 bytes `crc32`. Nếu lệch, gửi lại `0x0A IMAGE_CHUNK_REQ` cho `chunkIndex` đó.
> 2. Khi đủ `totalChunks`, ghép lại thành file ảnh hoàn chỉnh và đối chiếu `totalBytes` + `SHA-256(fullImage)` với `imageChecksum` từ `0x09 GAME_START` (hoặc `0x12 SPECTATOR_JOIN_RES`).
> 3. Chỉ khi toàn vẹn 100%, Client mới được cắt mảnh ghép và gửi `0x18 CLIENT_READY` lên Server.

#### `0x18` — `CLIENT_READY` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu mà Client đã tải đủ 100% ảnh, kiểm tra toàn vẹn và cắt mảnh hoàn tất. |

```json
{
  "matchId": "match_20261213_01"
}
```

> **Cơ chế đồng bộ sẵn sàng (2-Client Barrier):** Server giữ phòng ở trạng thái `LOADING_IMAGE` (chưa đếm giờ) cho tới khi nhận đủ `0x18 CLIENT_READY` từ **cả 2 người chơi**. Khi người chơi thứ 2 báo sẵn sàng, Server chuyển phòng sang `PLAYING`, chốt mốc thời gian bắt đầu thực tế và phát `0x0F BOARD_STATE_SYNC` khởi tạo tới cả 2 Client.

---

### 3.5. Nhóm Gameplay Realtime (`0x0C` – `0x0F`)

#### `0x0C` — `PIECE_MOVE` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `pieceId` | `int` | Required | ID mảnh ghép (`0` đến `totalPieces - 1`). |
| `x` | `double` | Required | Tọa độ X chuẩn hóa (`0.0` – `1.0`). |
| `y` | `double` | Required | Tọa độ Y chuẩn hóa (`0.0` – `1.0`). |
| `isDrop` | `boolean` | Required | `false` khi đang kéo mảnh; `true` khi người chơi thả tay để Server kiểm tra khớp ô. |
| `clientTimestamp` | `long` | Required | Thời điểm thao tác phía Client (`epochMillis` UTC). |

```json
{
  "matchId": "match_20261213_01",
  "pieceId": 5,
  "x": 0.482,
  "y": 0.315,
  "isDrop": true,
  "clientTimestamp": 1765632045100
}
```

#### `0x0D` — `PIECE_MOVE_BROADCAST` (`S -> Broadcast`)
*(Gửi tới đối thủ và các khán giả đang xem trận; không cần gửi ngược lại cho người vừa gửi).*
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `playerId` | `string` | Required | ID của người chơi đang di chuyển mảnh. |
| `pieceId` | `int` | Required | ID mảnh ghép. |
| `x` | `double` | Required | Tọa độ X chuẩn hóa (`0.0` – `1.0`). |
| `y` | `double` | Required | Tọa độ Y chuẩn hóa (`0.0` – `1.0`). |
| `timestamp` | `long` | Required | Thời điểm Server phát (`epochMillis` UTC). |

```json
{
  "matchId": "match_20261213_01",
  "playerId": "usr_8f3a12",
  "pieceId": 5,
  "x": 0.482,
  "y": 0.315,
  "timestamp": 1765632045125
}
```

#### `0x0E` — `PIECE_LOCKED` (`S -> Broadcast`)
*(Server phát sau khi xác thực mảnh ghép đã vào đúng vị trí mục tiêu).*
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `playerId` | `string` | Required | ID người chơi vừa ghép đúng mảnh. |
| `pieceId` | `int` | Required | ID mảnh ghép được khóa. |
| `targetRow` | `int` | Required | Chỉ số hàng đúng trên lưới (`0` đến `gridRows - 1`). |
| `targetCol` | `int` | Required | Chỉ số cột đúng trên lưới (`0` đến `gridCols - 1`). |
| `lockedCount` | `int` | Required | Tổng số mảnh người chơi này đã khóa đúng tính tới hiện tại. |
| `totalPieces` | `int` | Required | Tổng số mảnh của ván đấu. |
| `timestamp` | `long` | Required | Thời điểm khóa mảnh (`epochMillis` UTC). |

```json
{
  "matchId": "match_20261213_01",
  "playerId": "usr_8f3a12",
  "pieceId": 5,
  "targetRow": 1,
  "targetCol": 1,
  "lockedCount": 4,
  "totalPieces": 16,
  "timestamp": 1765632045130
}
```

#### `0x0F` — `BOARD_STATE_SYNC` (`S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `remainingMs` | `long` | Required | Thời gian còn lại của trận (ms). |
| `totalPieces` | `int` | Required | Tổng số mảnh ghép. |
| `boards` | `array<object>` | Required | Trạng thái bảng đấu của 2 người chơi. |
| `boards[].playerId` | `string` | Required | ID người chơi. |
| `boards[].nickname` | `string` | Required | Nickname người chơi. |
| `boards[].connected` | `boolean` | Required | Trạng thái kết nối hiện tại (`true`/`false`). |
| `boards[].lockedCount` | `int` | Required | Số mảnh đã khóa đúng. |
| `boards[].lockedPieces` | `array<object>` | Required | Danh sách mảnh đã khóa (`pieceId`, `targetRow`, `targetCol`). |
| `boards[].loosePieces` | `array<object>` | Optional | Danh sách mảnh chưa khóa kèm vị trí (`pieceId`, `x`, `y`). |
| `timestamp` | `long` | Required | Thời điểm tạo snapshot (`epochMillis` UTC). |

```json
{
  "matchId": "match_20261213_01",
  "remainingMs": 142500,
  "totalPieces": 16,
  "boards": [
    {
      "playerId": "usr_8f3a12",
      "nickname": "nguyen_van_a",
      "connected": true,
      "lockedCount": 1,
      "lockedPieces": [
        { "pieceId": 5, "targetRow": 1, "targetCol": 1 }
      ],
      "loosePieces": [
        { "pieceId": 0, "x": 0.12, "y": 0.85 }
      ]
    },
    {
      "playerId": "usr_9c2b01",
      "nickname": "tran_thi_b",
      "connected": true,
      "lockedCount": 0,
      "lockedPieces": [],
      "loosePieces": []
    }
  ],
  "timestamp": 1765632067500
}
```

---

### 3.6. Nhóm Khán giả & Kết thúc (`0x10` – `0x13`)

#### `0x10` — `MATCH_LIST_SYNC` (`S -> Broadcast` / `S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matches` | `array<object>` | Required | Danh sách các trận đang diễn ra. |
| `matches[].matchId` | `string` | Required | Mã trận đấu. |
| `matches[].player1Nickname` | `string` | Required | Tên người chơi 1. |
| `matches[].player2Nickname` | `string` | Required | Tên người chơi 2. |
| `matches[].player1Locked` | `int` | Required | Số mảnh đã khóa của người chơi 1. |
| `matches[].player2Locked` | `int` | Required | Số mảnh đã khóa của người chơi 2. |
| `matches[].totalPieces` | `int` | Required | Tổng số mảnh của ván đấu. |
| `matches[].spectatorCount` | `int` | Required | Số khán giả đang theo dõi. |
| `matches[].startTime` | `long` | Required | Thời điểm bắt đầu trận (`epochMillis` UTC). |
| `timestamp` | `long` | Required | Thời điểm đồng bộ (`epochMillis` UTC). |

```json
{
  "matches": [
    {
      "matchId": "match_20261213_01",
      "player1Nickname": "nguyen_van_a",
      "player2Nickname": "tran_thi_b",
      "player1Locked": 4,
      "player2Locked": 3,
      "totalPieces": 16,
      "spectatorCount": 2,
      "startTime": 1765632030000
    }
  ],
  "timestamp": 1765632068000
}
```

#### `0x11` — `SPECTATOR_JOIN_REQ` (`C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu khán giả muốn xem trực tiếp. |

```json
{
  "matchId": "match_20261213_01"
}
```

#### `0x12` — `SPECTATOR_JOIN_RES` (`S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `success` | `boolean` | Required | `true` nếu vào xem thành công. |
| `matchId` | `string` | Required | Mã trận đấu. |
| `imageInfo` | `object` | Optional | Thông số ảnh để khán giả tải về via `0x0A`/`0x0B`: `{imageId, gridRows, gridCols, totalPieces, totalBytes, chunkSize, totalChunks, imageChecksum}`. |
| `boardState` | `object` | Optional | Trạng thái 2 bàn đấu hiện tại (cấu trúc giống `0x0F BOARD_STATE_SYNC`). |
| `message` | `string` | Optional | Thông báo lỗi nếu `success = false`. |

```json
{
  "success": true,
  "matchId": "match_20261213_01",
  "imageInfo": {
    "imageId": "img_landscape_04",
    "gridRows": 4,
    "gridCols": 4,
    "totalPieces": 16,
    "totalBytes": 245760,
    "chunkSize": 32768,
    "totalChunks": 8,
    "imageChecksum": "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
  },
  "boardState": {
    "matchId": "match_20261213_01",
    "remainingMs": 142500,
    "totalPieces": 16,
    "boards": [],
    "timestamp": 1765632067500
  }
}
```

#### `0x13` — `GAME_OVER` (`S -> Broadcast`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `matchId` | `string` | Required | Mã trận đấu. |
| `result` | `string` | Required | Kết quả chung cuộc: `"WIN"` hoặc `"DRAW"`. |
| `winnerId` | `string` | Optional | `playerId` người thắng (`null` nếu `"DRAW"`). |
| `reason` | `string` | Required | Lý do kết thúc: `"COMPLETED"` (hoàn thành 100%), `"TIMEOUT"` (hết giờ), `"OPPONENT_DISCONNECTED"` (đối thủ rớt mạng). |
| `results` | `array<object>` | Required | Thành tích từng người (`playerId`, `nickname`, `lockedCount`, `finishTimeMs`). |
| `finishedAt` | `long` | Required | Thời điểm kết thúc (`epochMillis` UTC). |

```json
{
  "matchId": "match_20261213_01",
  "result": "WIN",
  "winnerId": "usr_8f3a12",
  "reason": "COMPLETED",
  "results": [
    { "playerId": "usr_8f3a12", "nickname": "nguyen_van_a", "lockedCount": 16, "finishTimeMs": 95400 },
    { "playerId": "usr_9c2b01", "nickname": "tran_thi_b", "lockedCount": 13, "finishTimeMs": 95400 }
  ],
  "finishedAt": 1765632125400
}
```

---

### 3.7. Nhóm Duy trì kết nối — Heartbeat (`0x14` – `0x15`)

#### `0x14` — `PING` (`C -> S` / `S -> C`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `seq` | `int` | Optional | Số thứ tự gói `PING` tăng dần do Client sinh để đối chiếu đúng gói `PONG` và đo RTT bằng `Stopwatch`. |
| `timestamp` | `long` | Optional | Mốc thời gian gửi (`epochMillis` UTC) dùng để tính RTT (độ trễ mạng). Có thể gửi `{}` nếu không đo RTT. |

```json
{
  "seq": 1,
  "timestamp": 1765632130000
}
```

#### `0x15` — `PONG` (`S -> C` / `C -> S`)
| Trường | Kiểu | Bắt buộc | Mô tả |
| :--- | :--- | :---: | :--- |
| `seq` | `int` | Optional | Trả nguyên giá trị `seq` nhận từ gói `PING` tương ứng. |
| `timestamp` | `long` | Optional | Trả nguyên giá trị `timestamp` nhận từ gói `PING` tương ứng. |
| `serverTime` | `long` | Optional | Thời gian hiện tại trên Server (`epochMillis` UTC). |

```json
{
  "seq": 1,
  "timestamp": 1765632130000,
  "serverTime": 1765632130018
}
```