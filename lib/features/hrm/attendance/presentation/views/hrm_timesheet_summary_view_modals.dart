part of 'hrm_timesheet_summary_view.dart';

extension _HrmTimesheetModals on _HrmTimesheetSummaryViewState {
  Future<void> _handleCalculateTimesheet() async {
    if (_isCalculatingTimesheet) return;
    _rebuild(() => _isCalculatingTimesheet = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
            SizedBox(width: 10),
            Text('hrm_ops.timesheet.calc.in_progress'.tr()),
          ],
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      final res = await _attendanceService.calculateTimesheet(month: _timesheetMonthKey);
      await _refreshTimesheetBoard();

      if (!mounted) return;
      if (res != null) {
        final notice = res.abnormal > 0
            ? 'hrm_ops.timesheet.calc.done_abnormal'.tr(args: {'count': res.count, 'abnormal': res.abnormal})
            : 'hrm_ops.timesheet.calc.done_ok'.tr(args: {'count': res.count});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(notice),
            backgroundColor: res.abnormal > 0 ? WebPalette.warning600Xd97706 : WebPalette.success500,
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('hrm_ops.timesheet.calc.failed'.tr()), backgroundColor: WebPalette.danger400Xef4444),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('hrm_ops.timesheet.calc.error'.tr(args: {'error': e})),
            backgroundColor: WebPalette.danger400Xef4444,
          ),
        );
      }
    } finally {
      if (mounted) _rebuild(() => _isCalculatingTimesheet = false);
    }
  }

  // ==========================================
  // CHỐT ĐƠN TỪ (CLOSE REQUESTS - API THẬT)
  // ==========================================
  void _showCloseRequestsModal() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        bool isLoadingState = true;
        HrmMonthCloseState? closeState;
        bool isSubmitting = false;

        return StatefulBuilder(
          builder: (dialogCtx, setModalState) {
            if (isLoadingState) {
              _attendanceService
                  .getTimesheetCloseState(month: _timesheetMonthKey)
                  .then((s) {
                    if (dialogCtx.mounted) {
                      setModalState(() {
                        closeState = s;
                        isLoadingState = false;
                      });
                    }
                  })
                  .catchError((err) {
                    if (dialogCtx.mounted) {
                      setModalState(() {
                        isLoadingState = false;
                      });
                    }
                  });
            }

            final blockers = closeState?.blockersForRequests ?? [];
            final hasBlockers = blockers.isNotEmpty;

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Container(
                padding: const EdgeInsets.all(22),
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header Row: Title & Close Button
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'hrm_ops.timesheet.close_requests.title'.tr(args: {'month': _timesheetMonthKey}),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'hrm_ops.timesheet.close_requests.desc'.tr(),
                                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: isSubmitting ? null : () => Navigator.pop(ctx),
                          borderRadius: BorderRadius.circular(20),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(Icons.close_rounded, size: 20, color: WebPalette.neutral400),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (isLoadingState)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: WebPalette.warning500),
                            ),
                            SizedBox(height: 10),
                            Text(
                              'hrm_ops.timesheet.close_requests.checking'.tr(),
                              style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                            ),
                          ],
                        ),
                      )
                    else if (hasBlockers)
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxHeight: 220),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: WebPalette.primary50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.primary300Xfde68a),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'hrm_ops.timesheet.blockers'.tr(),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.warning700Xb45309),
                            ),
                            const SizedBox(height: 8),
                            Flexible(
                              child: SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: blockers
                                      .map(
                                        (b) => Padding(
                                          padding: const EdgeInsets.only(bottom: 6),
                                          child: Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                '• ',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                  color: WebPalette.warning700Xb45309,
                                                ),
                                              ),
                                              Expanded(
                                                child: Text(
                                                  b.displayText,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    color: WebPalette.warning800X92400e,
                                                    height: 1.35,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100Xf0fdf4,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.success100Xbbf7d0),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.check_circle_outline_rounded, color: WebPalette.success500, size: 20),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'hrm_ops.timesheet.close_requests.all_clear'.tr(),
                                style: TextStyle(fontSize: 12.5, color: WebPalette.success700X166534, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 20),

                    // Action Buttons Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: WebPalette.neutral600,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: WebPalette.neutral300),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text(
                            'hrm_ops.timesheet.skip'.tr(),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton(
                          onPressed: (hasBlockers || isLoadingState || isSubmitting)
                              ? (hasBlockers
                                    ? () {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('hrm_ops.timesheet.close_requests.blocked'.tr()),
                                            backgroundColor: WebPalette.danger500,
                                          ),
                                        );
                                      }
                                    : null)
                              : () async {
                                  setModalState(() => isSubmitting = true);
                                  final res = await _attendanceService.closeRequests(month: _timesheetMonthKey);
                                  if (!dialogCtx.mounted) return;

                                  if (res['success'] == true) {
                                    Navigator.pop(ctx);
                                    await _refreshTimesheetBoard();
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'hrm_ops.timesheet.close_requests.done'.tr(
                                              args: {'month': _timesheetMonthKey},
                                            ),
                                          ),
                                          backgroundColor: WebPalette.success500,
                                        ),
                                      );
                                    }
                                  } else {
                                    setModalState(() => isSubmitting = false);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            res['message']?.toString() ??
                                                'hrm_ops.timesheet.close_requests.failed'.tr(),
                                          ),
                                          backgroundColor: WebPalette.danger500,
                                        ),
                                      );
                                    }
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: hasBlockers ? WebPalette.primary300Xfde68a : WebPalette.warning500,
                            foregroundColor: hasBlockers ? WebPalette.warning700Xb45309 : Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : Text(
                                  'hrm_ops.timesheet.close_requests.confirm'.tr(),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: hasBlockers ? WebPalette.warning700Xb45309 : Colors.white,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showCloseTimesheetModal() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        bool isLoadingState = true;
        HrmMonthCloseState? closeState;
        String? loadError;
        bool isSubmitting = false;
        bool hasFetched = false;

        return StatefulBuilder(
          builder: (dialogCtx, setModalState) {
            void fetchState() async {
              try {
                final state = await _attendanceService.getTimesheetCloseState(month: _timesheetMonthKey);
                setModalState(() {
                  closeState = state;
                  isLoadingState = false;
                  loadError = state == null ? 'hrm_ops.timesheet.close.load_error'.tr() : null;
                });
              } catch (e) {
                setModalState(() {
                  isLoadingState = false;
                  loadError = 'hrm_ops.timesheet.close.load_conn_error'.tr(args: {'error': e});
                });
              }
            }

            if (!hasFetched) {
              hasFetched = true;
              fetchState();
            }

            final blockers = closeState?.blockersForLock ?? [];
            final hasBlockers = blockers.isNotEmpty;

            return Dialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              backgroundColor: Colors.white,
              insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
              child: Container(
                padding: const EdgeInsets.all(20),
                constraints: const BoxConstraints(maxWidth: 480),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'hrm_ops.timesheet.close.title'.tr(args: {'month': _timesheetMonthKey}),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  'hrm_ops.timesheet.close.desc'.tr(),
                                  style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: isSubmitting ? null : () => Navigator.pop(ctx),
                            borderRadius: BorderRadius.circular(20),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Icons.close_rounded, size: 20, color: WebPalette.neutral400),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Loading or Content
                      if (isLoadingState)
                        Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Column(
                              children: [
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2.5, color: WebPalette.warning600Xd97706),
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'hrm_ops.timesheet.close.checking'.tr(),
                                  style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (loadError != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: WebPalette.danger50Xfef2f2,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.danger100Xfecaca),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline_rounded, color: WebPalette.danger500, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  loadError!,
                                  style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  setModalState(() {
                                    isLoadingState = true;
                                    loadError = null;
                                  });
                                  fetchState();
                                },
                                child: Text(
                                  'common.retry'.tr(),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (hasBlockers)
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxHeight: 250),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: WebPalette.primary50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.primary300Xfde68a),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'hrm_ops.timesheet.blockers'.tr(),
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.warning800X92400e),
                              ),
                              const SizedBox(height: 8),
                              Flexible(
                                child: SingleChildScrollView(
                                  physics: const BouncingScrollPhysics(),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: blockers.map((b) {
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  '• ',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                    color: WebPalette.warning700Xb45309,
                                                  ),
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    b.displayText,
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w600,
                                                      color: WebPalette.warning800X92400e,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (b.items.isNotEmpty)
                                              Padding(
                                                padding: const EdgeInsets.only(left: 12, top: 4),
                                                child: Column(
                                                  children: b.items.map((item) {
                                                    final desc =
                                                        '${item.employeeCode.isNotEmpty ? item.employeeCode : ""} ${item.employeeName.isNotEmpty ? "- ${item.employeeName}" : ""} ${item.date.isNotEmpty ? "- ${item.date}" : ""}: ${item.reason}'
                                                            .trim();
                                                    return Padding(
                                                      padding: const EdgeInsets.only(bottom: 4),
                                                      child: Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              desc,
                                                              style: const TextStyle(
                                                                fontSize: 11.5,
                                                                color: WebPalette.warning800X92400e,
                                                                height: 1.3,
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                          const SizedBox(width: 8),
                                                          InkWell(
                                                            onTap: () {
                                                              Navigator.pop(ctx);
                                                              _rebuild(() {
                                                                _timesheetSearchQuery = item.employeeCode.isNotEmpty
                                                                    ? item.employeeCode
                                                                    : item.employeeName;
                                                              });
                                                              ScaffoldMessenger.of(context).showSnackBar(
                                                                SnackBar(
                                                                  content: Text(
                                                                    'hrm_ops.timesheet.close.filter_to'.tr(
                                                                      args: {
                                                                        'code': item.employeeCode,
                                                                        'name': item.employeeName,
                                                                        'reason': item.reason,
                                                                      },
                                                                    ),
                                                                  ),
                                                                  backgroundColor: WebPalette.warning600Xd97706,
                                                                ),
                                                              );
                                                            },
                                                            child: Text(
                                                              'hrm_ops.timesheet.close.open_cell'.tr(),
                                                              style: TextStyle(
                                                                fontSize: 11.5,
                                                                fontWeight: FontWeight.w600,
                                                                color: WebPalette.neutral900,
                                                                decoration: TextDecoration.underline,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    );
                                                  }).toList(),
                                                ),
                                              ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100Xf0fdf4,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.success100Xbbf7d0),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle_outline_rounded, color: WebPalette.success500, size: 20),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'hrm_ops.timesheet.close.all_clear'.tr(),
                                  style: TextStyle(fontSize: 12.5, color: WebPalette.success700X166534, height: 1.35),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 20),

                      // Action buttons
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: WebPalette.neutral600,
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: WebPalette.neutral300),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: Text(
                              'hrm_ops.timesheet.skip'.tr(),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: (isLoadingState || isSubmitting)
                                ? null
                                : hasBlockers
                                ? () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('hrm_ops.timesheet.close.blocked'.tr()),
                                        backgroundColor: WebPalette.danger500,
                                      ),
                                    );
                                  }
                                : () async {
                                    setModalState(() => isSubmitting = true);
                                    final res = await _attendanceService.closeTimesheet(month: _timesheetMonthKey);
                                    if (res['success'] == true) {
                                      await _refreshTimesheetBoard();
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'hrm_ops.timesheet.close.done'.tr(args: {'month': _timesheetMonthKey}),
                                            ),
                                            backgroundColor: WebPalette.success500,
                                          ),
                                        );
                                      }
                                    } else {
                                      setModalState(() => isSubmitting = false);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              res['message']?.toString() ?? 'hrm_ops.timesheet.close.failed'.tr(),
                                            ),
                                            backgroundColor: WebPalette.danger500,
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: hasBlockers ? WebPalette.primary300Xfde68a : WebPalette.warning500,
                              foregroundColor: hasBlockers ? WebPalette.warning700Xb45309 : Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(
                                    'hrm_ops.timesheet.close.confirm'.tr(),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: hasBlockers ? WebPalette.warning700Xb45309 : Colors.white,
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showReopenTimesheetModal() {
    final reasonCtrl = TextEditingController();
    bool isSubmitting = false;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: Container(
            padding: const EdgeInsets.all(22),
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'hrm_ops.timesheet.reopen.title'.tr(args: {'month': _timesheetMonthKey}),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'hrm_ops.timesheet.reopen.desc'.tr(),
                            style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: isSubmitting ? null : () => Navigator.pop(ctx),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close_rounded, size: 20, color: WebPalette.neutral400),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: reasonCtrl,
                  decoration: InputDecoration(
                    labelText: 'hrm_ops.timesheet.reopen.reason_label'.tr(),
                    hintText: 'hrm_ops.timesheet.reopen.reason_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: WebPalette.neutral600,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: WebPalette.neutral300),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        'hrm_ops.timesheet.skip'.tr(),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: isSubmitting
                          ? null
                          : () async {
                              final reason = reasonCtrl.text.trim();
                              if (reason.isEmpty) {
                                ScaffoldMessenger.of(
                                  ctx,
                                ).showSnackBar(const SnackBar(content: Text('Vui lòng nhập lý do mở lại bảng công')));
                                return;
                              }
                              setModalState(() => isSubmitting = true);
                              final res = await _attendanceService.reopenTimesheet(
                                month: _timesheetMonthKey,
                                reason: reason,
                              );
                              if (res['success'] == true) {
                                await _refreshTimesheetBoard();
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'hrm_ops.timesheet.reopen.done'.tr(args: {'month': _timesheetMonthKey}),
                                      ),
                                      backgroundColor: WebPalette.success500,
                                    ),
                                  );
                                }
                              } else {
                                setModalState(() => isSubmitting = false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        res['message']?.toString() ?? 'hrm_ops.timesheet.reopen.failed'.tr(),
                                      ),
                                      backgroundColor: WebPalette.danger500,
                                    ),
                                  );
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.info500,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      child: isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'hrm_ops.timesheet.reopen.confirm'.tr(),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(reasonCtrl.dispose);
  }

  // ==========================================
  // XUẤT CSV BẢNG CÔNG (ĐỒNG BỘ CHUẨN WEB ENTERPRISE PLATFORM)
  // ==========================================
}
