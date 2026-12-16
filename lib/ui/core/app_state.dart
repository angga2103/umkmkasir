import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/backup_repository.dart';
import '../../data/repositories/consignment_repository.dart';
import '../../data/repositories/customer_repository.dart';
import '../../data/repositories/debt_repository.dart';
import '../../data/repositories/product_repository.dart';
import '../../data/repositories/report_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/user_account.dart';
import '../../services/printer/bluetooth_printer_service.dart';

class AppState extends ChangeNotifier {
  AppState({
    ProductRepository? productRepo,
    CustomerRepository? customerRepo,
    TransactionRepository? transactionRepo,
    DebtRepository? debtRepo,
    ReportRepository? reportRepo,
    SettingsRepository? settingsRepo,
    AuthRepository? authRepo,
    BackupRepository? backupRepo,
    BluetoothPrinterService? printerService,
  })  : productRepo = productRepo ?? ProductRepository(),
        customerRepo = customerRepo ?? CustomerRepository(),
        transactionRepo = transactionRepo ?? TransactionRepository(),
        debtRepo = debtRepo ?? DebtRepository(),
        reportRepo = reportRepo ?? ReportRepository(),
        settingsRepo = settingsRepo ?? SettingsRepository(),
        authRepo = authRepo ?? AuthRepository(),
        printerService = printerService ?? BluetoothPrinterService() {
    this.backupRepo = backupRepo ?? BackupRepository(authRepo: this.authRepo);
    consignmentRepo = ConsignmentRepository(
      productRepository: this.productRepo,
      transactionRepository: this.transactionRepo,
    );
  }

  final ProductRepository productRepo;
  final CustomerRepository customerRepo;
  final TransactionRepository transactionRepo;
  final DebtRepository debtRepo;
  final ReportRepository reportRepo;
  final SettingsRepository settingsRepo;
  final AuthRepository authRepo;
  late final BackupRepository backupRepo;
  final BluetoothPrinterService printerService;
  late final ConsignmentRepository consignmentRepo;

  AppSettings _settings = const AppSettings();
  late UserAccount _activeUser;
  bool _initialized = false;
  int _dataRevision = 0;

  AppSettings get settings => _settings;
  UserAccount get activeUser => _activeUser;
  bool get isAdmin => _activeUser.role == UserRole.admin;
  bool get initialized => _initialized;
  int get dataRevision => _dataRevision;

  Future<void> initialize() async {
    await settingsRepo.initDefaultsIfEmpty();
    await authRepo.seedDefaultUsersIfEmpty();
    await productRepo.seedDefaultDataIfEmpty();
    await customerRepo.seedDefaultCustomersIfEmpty();
    await debtRepo.checkOverdueDebts();
    _settings = await settingsRepo.getSettings();
    _activeUser = await authRepo.getActiveUser();
    await printerService.refreshStatus(
      savedMac: _settings.printerMac,
      savedName: _settings.printerName,
    );
    _initialized = true;
    notifyListeners();
  }

  Future<void> reloadSettings() async {
    _settings = await settingsRepo.getSettings();
    _activeUser = await authRepo.getActiveUser();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    await settingsRepo.saveSettings(next);
    _settings = next;
    notifyListeners();
  }

  Future<void> switchUserRole({
    required String targetUserId,
    String? adminPassword,
  }) async {
    _activeUser = await authRepo.switchUserRole(
      targetUserId: targetUserId,
      adminPassword: adminPassword,
    );
    notifyListeners();
  }

  void notifyDataChanged() {
    _dataRevision++;
    notifyListeners();
  }
}
