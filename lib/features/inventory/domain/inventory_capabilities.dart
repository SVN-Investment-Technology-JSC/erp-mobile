/// Quyền giao diện của module Kho (web `GET /capabilities` → `InventoryPermissionsContext`).
/// Chỉ để ẩn/hiện nút; mọi thao tác vẫn được API kiểm tra lại.
class InventoryCapabilities {
  final bool canManage;
  final bool canWriteTransactions;
  final bool canWriteQuality;
  final bool canApproveDocuments;
  final bool canCreateStocktake;
  final bool canApproveStocktake;

  /// `inventory.cost.read`: xem giá vốn, giá nhập, giá trị tồn. Server không gửi các trường này cho người thiếu quyền; cờ này để ẩn
  /// cột, ô tương ứng thay vì hiện số 0. Chưa tải xong quyền (hoặc lỗi) thì ẩn.
  final bool canReadCost;

  /// `inventory.cost.write`: sửa giá nhập, giá vốn của vật tư và thiết bị (đã nằm trong quyền quản lý kho).
  final bool canWriteCost;

  const InventoryCapabilities({
    this.canManage = false,
    this.canWriteTransactions = false,
    this.canWriteQuality = false,
    this.canApproveDocuments = false,
    this.canCreateStocktake = false,
    this.canApproveStocktake = false,
    this.canReadCost = false,
    this.canWriteCost = false,
  });

  static const none = InventoryCapabilities();

  factory InventoryCapabilities.fromJson(Map<String, dynamic> json) => InventoryCapabilities(
        canManage: json['canManage'] == true,
        canWriteTransactions: json['canWriteTransactions'] == true,
        canWriteQuality: json['canWriteQuality'] == true,
        canApproveDocuments: json['canApproveDocuments'] == true,
        canCreateStocktake: json['canCreateStocktake'] == true,
        canApproveStocktake: json['canApproveStocktake'] == true,
        // Server cũ chưa trả cờ giá vốn: giữ hành vi cũ (hiện), server vẫn che số.
        canReadCost: json['canReadCost'] != false,
        canWriteCost: json.containsKey('canWriteCost') ? json['canWriteCost'] == true : json['canManage'] == true,
      );
}
