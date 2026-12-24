import '../../../core/config/app_environment.dart';
import '../domain/connect_crm_repository.dart';
import 'api/api_connect_crm.dart';
import 'api/staff_connect_api.dart';
import 'connect_services.dart';
import 'mock/mock_connect_crm.dart';

/// Điểm cấp repository của phần Connect ↔ CRM (M4). Theo chế độ của [ConnectServices]: mock khi `connectUseMock` hoặc khi test đã gọi
/// `ConnectServices.useMock` (thẻ ghi thẳng vào kho chat giả), không thì API thật. Test gán [useMock] / [useApi] tường minh.
class ConnectCrmServices {
  ConnectCrmServices._();
  static final ConnectCrmServices instance = ConnectCrmServices._();

  MockConnectCrm? mock;
  bool _ready = false;
  StaffConnectApi? _staffApi;
  late ConnectStaffCrmRepository _staff;
  late ConnectErpCardRepository _staffCards;
  final Map<String, ConnectCustomerCrmRepository> _customers = {};
  final Map<String, ConnectErpCardRepository> _customerCards = {};

  void ensureReady() {
    if (_ready) return;
    final services = ConnectServices.instance..ensureReady();
    if (AppEnvironment.connectUseMock || services.mockBackend != null) {
      useMock(MockConnectCrm(backend: services.mockBackend));
    } else {
      useApi();
    }
  }

  void useMock([MockConnectCrm? m]) {
    final crm = m ?? MockConnectCrm(backend: ConnectServices.instance.mockBackend);
    mock = crm;
    _staff = crm.staff;
    _staffCards = crm.cards(staff: true);
    _customers.clear();
    _customerCards.clear();
    _ready = true;
  }

  void useApi({StaffConnectApi? staffApi}) {
    mock = null;
    _staffApi = staffApi ?? StaffConnectApi();
    _staff = ApiConnectStaffCrmRepository(staffCrmCall(_staffApi!));
    _staffCards = ApiConnectErpCardRepository(staffCrmCall(_staffApi!));
    _customers.clear();
    _customerCards.clear();
    _ready = true;
  }

  /// Về trạng thái chưa chọn (test).
  void reset() {
    _ready = false;
    mock = null;
    _customers.clear();
    _customerCards.clear();
  }

  ConnectStaffCrmRepository get staff {
    ensureReady();
    return _staff;
  }

  ConnectErpCardRepository get staffCards {
    ensureReady();
    return _staffCards;
  }

  /// Tab "Đơn hàng" của khách cho doanh nghiệp [tenantCode] (thẻ của đúng doanh nghiệp đó trong ví).
  ConnectCustomerCrmRepository customer(String tenantCode) {
    ensureReady();
    final code = tenantCode.toLowerCase();
    return _customers[code] ??= mock?.customer(code) ?? ApiConnectCustomerCrmRepository(customerCrmCall(ConnectServices.instance.customerClientFor(code)));
  }

  /// Thẻ ERP trong chat của khách ở doanh nghiệp [tenantCode].
  ConnectErpCardRepository customerCards(String tenantCode) {
    ensureReady();
    final code = tenantCode.toLowerCase();
    return _customerCards[code] ??= mock?.cards(staff: false, tenantCode: code) ?? ApiConnectErpCardRepository(customerCrmCall(ConnectServices.instance.customerClientFor(code)));
  }
}
