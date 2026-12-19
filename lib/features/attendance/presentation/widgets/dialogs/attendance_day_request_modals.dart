part of 'attendance_day_modals.dart';

  Widget _buildModalRequestsTab(List<HrmDayRequest> requests) {
    if (requests.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.only(top: 8, left: 4),
        child: Text(
          'attendance.day.no_requests'.tr(),
          style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
        ),
      );
    }

    return Column(
      children: requests.map((req) {
        Color badgeBg = WebPalette.primary100Xfef3c7;
        Color badgeColor = WebPalette.warning600Xd97706;
        String badgeText = 'attendance.day.req_status.pending'.tr();

        if (req.status == 'APPROVED') {
          badgeBg = WebPalette.success50Xecfdf5;
          badgeColor = WebPalette.success600X059669;
          badgeText = 'attendance.day.req_status.approved'.tr();
        } else if (req.status == 'REJECTED') {
          badgeBg = WebPalette.danger50Xfef2f2;
          badgeColor = WebPalette.danger500;
          badgeText = 'attendance.day.req_status.rejected'.tr();
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      req.label ?? (req.reasonName ?? req.kind),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    if (req.fromAt != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        req.fromAt!.length >= 10 ? req.fromAt!.substring(0, 10) : req.fromAt!,
                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: badgeColor),
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  String _formatDateTimeVn(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '';
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return isoString;
    final vn = (dt.isUtc || isoString.endsWith('Z')) ? dt.toLocal() : dt;
    final h = vn.hour.toString().padLeft(2, '0');
    final min = vn.minute.toString().padLeft(2, '0');
    final d = vn.day.toString().padLeft(2, '0');
    final m = vn.month.toString().padLeft(2, '0');
    final y = vn.year.toString();
    return '$h:$min $d/$m/$y';
  }

  String _formatRequestTimeRange(HrmDayRequest req) {
    final from = _formatDateTimeVn(req.fromAt);
    final to = _formatDateTimeVn(req.toAt);
    if (from.isEmpty || to.isEmpty) return from.isNotEmpty ? from : to;
    return '$from -> $to';
  }

  String _formatMinutesToHours(int? minutes) {
    if (minutes == null || minutes <= 0) return '0:00';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '$h:${m.toString().padLeft(2, '0')}';
  }

  String _getRequestLetter(String kind) {
    switch (kind.toUpperCase()) {
      case 'LEAVE':
        return 'attendance.day.letter.leave'.tr();
      case 'OT':
        return 'attendance.day.letter.ot'.tr();
      case 'TRIP':
        return 'attendance.day.letter.trip'.tr();
      case 'CORRECTION':
        return 'attendance.day.letter.correction'.tr();
      case 'SHIFT_CHANGE':
        return 'attendance.day.letter.shift_change'.tr();
      case 'CUSTOM':
        return 'attendance.day.letter.custom'.tr();
      case 'ABSENCE':
        return 'hrm_absence.day.letter'.tr();
      default:
        return 'attendance.day.letter.leave'.tr();
    }
  }

  String _getRequestKindLabel(String kind) {
    switch (kind.toUpperCase()) {
      case 'LEAVE':
        return 'attendance.day.kind.leave'.tr();
      case 'OT':
        return 'attendance.day.kind.ot'.tr();
      case 'TRIP':
        return 'attendance.day.kind.trip'.tr();
      case 'CORRECTION':
        return 'attendance.day.kind.correction'.tr();
      case 'SHIFT_CHANGE':
        return 'attendance.day.kind.shift_change'.tr();
      case 'CUSTOM':
        return 'attendance.day.kind.custom'.tr();
      case 'ABSENCE':
        return 'hrm_absence.type_title'.tr();
      default:
        return 'attendance.day.kind.default'.tr();
    }
  }

  String _getRequestSummary(HrmDayRequest req) {
    if (req.kind == 'ABSENCE') {
      return absenceDayLabel(
        fromAt: req.fromAt,
        toAt: req.toAt,
        reasonName: req.reasonName,
        label: req.label,
        treatment: req.absenceTreatment,
      );
    }
    final kindLabel = _getRequestKindLabel(req.kind);
    final label = req.label ?? (req.kind == 'LEAVE' ? 'attendance.day.leave.annual_name'.tr() : '');
    final minutes = req.minutes;
    String hoursPart = '';
    if (minutes != null && minutes > 0) {
      final hours = minutes / 60.0;
      final hoursStr = hours == hours.roundToDouble() ? hours.toInt().toString() : hours.toStringAsFixed(1);
      if (req.kind == 'OT') {
        hoursPart = 'attendance.day.summary.hours_approved'.tr(args: {'hours': hoursStr});
      } else if (req.kind == 'LEAVE') {
        hoursPart = 'attendance.day.summary.hours_paid'.tr(args: {'hours': hoursStr});
      } else {
        hoursPart = 'attendance.day.summary.hours'.tr(args: {'hours': hoursStr});
      }
    }

    final parts = <String>[];
    if (label.isNotEmpty) parts.add(label);
    if (hoursPart.isNotEmpty) parts.add(hoursPart);

    if (parts.isNotEmpty) {
      return '$kindLabel: ${parts.join(" - ")}';
    }
    return kindLabel;
  }

  Widget _buildAppliedRequestCard(BuildContext context, HrmDayRequest req) {
    final letter = _getRequestLetter(req.kind);
    final summary = _getRequestSummary(req);

    Color badgeBg = WebPalette.primary100Xfef3c7;
    Color badgeColor = WebPalette.warning600Xd97706;
    Color badgeBorder = WebPalette.primary300Xfde68a;
    String badgeText = 'attendance.day.req_status.pending'.tr();

    if (req.status == 'APPROVED') {
      badgeBg = WebPalette.success50Xecfdf5;
      badgeColor = WebPalette.success600X059669;
      badgeBorder = WebPalette.success200Xa7f3d0;
      badgeText = 'attendance.day.req_status.approved'.tr();
    } else if (req.status == 'REJECTED') {
      badgeBg = WebPalette.danger50Xfef2f2;
      badgeColor = WebPalette.danger500;
      badgeBorder = WebPalette.danger100Xfecaca;
      badgeText = 'attendance.day.req_status.rejected'.tr();
    }

    final timeRange = _formatRequestTimeRange(req);
    final createdStr = _formatDateTimeVn(req.createdAt);
    final hoursStr = _formatMinutesToHours(req.minutes);

    final details = <MapEntry<String, String>>[];
    if (timeRange.isNotEmpty) details.add(MapEntry('attendance.day.detail.time'.tr(), timeRange));
    if (req.kind != 'ABSENCE' && req.label != null && req.label!.isNotEmpty) details.add(MapEntry(req.kind == 'LEAVE' ? 'attendance.day.detail.leave_type'.tr() : 'attendance.day.detail.content'.tr(), req.label!));
    if (req.description != null && req.description!.isNotEmpty && req.description != req.label) {
      details.add(MapEntry('common.note'.tr(), req.description!));
    }
    if (req.kind == 'LEAVE' && req.minutes != null && req.minutes! > 0) {
      details.add(MapEntry('attendance.day.detail.paid_hours'.tr(), hoursStr));
    } else if (req.kind == 'OT' && req.minutes != null && req.minutes! > 0) {
      details.add(MapEntry('attendance.day.detail.ot_hours'.tr(), hoursStr));
    }
    if (createdStr.isNotEmpty) details.add(MapEntry('attendance.day.detail.created_at'.tr(), createdStr));

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: WebPalette.neutral800,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  letter,
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(
                      summary,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: badgeBorder),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => _showRequestDetailModal(context, req),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'attendance.day.open_request'.tr(),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.info500),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.open_in_new_rounded, size: 12, color: WebPalette.info500),
                  ],
                ),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...details.map((entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(
                          entry.key,
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          entry.value,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WebPalette.neutral800),
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }

  void _showRequestDetailModal(BuildContext context, HrmDayRequest req) {
    showAppModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _getRequestSummary(req),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              const SizedBox(height: 12),
              if (req.fromAt != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('attendance.day.detail_modal.time'.tr(args: {'value': _formatRequestTimeRange(req)}), style: const TextStyle(fontSize: 13, color: WebPalette.neutral700)),
                ),
              if (req.label != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('attendance.day.detail_modal.type'.tr(args: {'value': req.label}), style: const TextStyle(fontSize: 13, color: WebPalette.neutral700)),
                ),
              if (req.description != null && req.description!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('attendance.day.detail_modal.reason'.tr(args: {'value': req.description}), style: const TextStyle(fontSize: 13, color: WebPalette.neutral700)),
                ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('common.close'.tr()),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showDayPunchesDetailSheet(BuildContext context, String dateStr, HrmBoardDay? rawDay, AttendanceRecord? record, List<AttendanceRecord> history) {
    // Gather punches from record or history or rawDay checkIn/checkOut
    final punches = <AttendancePunch>[];
    if (record != null && record.punchList.isNotEmpty) {
      punches.addAll(record.punchList);
    } else {
      for (final h in history) {
        if (h.workDate == dateStr) {
          if (h.punchList.isNotEmpty) {
            punches.addAll(h.punchList);
          } else {
            if (h.firstCheckInAt != null) {
              punches.add(AttendancePunch(
                punchType: 'IN',
                occurredAt: h.firstCheckInAt!,
                verificationMethod: h.attendanceSource,
                siteName: h.matchedSiteName,
              ));
            }
            if (h.lastCheckOutAt != null) {
              punches.add(AttendancePunch(
                punchType: 'OUT',
                occurredAt: h.lastCheckOutAt!,
                verificationMethod: h.attendanceSource,
                siteName: h.matchedSiteName,
              ));
            }
          }
        }
      }
    }

    // Fallback to rawDay checkIn / checkOut if list still empty but check-in exists
    if (punches.isEmpty) {
      if (rawDay?.checkIn != null && rawDay!.checkIn!.isNotEmpty && rawDay.checkIn != '--:--') {
        punches.add(AttendancePunch(
          punchType: 'IN',
          occurredAt: '${dateStr}T${rawDay.checkIn}:00',
          verificationMethod: 'attendance.day.punch.device'.tr(),
          siteName: rawDay.shiftName,
        ));
      }
      if (rawDay?.checkOut != null && rawDay!.checkOut!.isNotEmpty && rawDay.checkOut != '--:--') {
        punches.add(AttendancePunch(
          punchType: 'OUT',
          occurredAt: '${dateStr}T${rawDay.checkOut}:00',
          verificationMethod: 'attendance.day.punch.device'.tr(),
          siteName: rawDay.shiftName,
        ));
      }
    }

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.75,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: WebPalette.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'attendance.day.punch.title'.tr(args: {'date': _formatDate(dateStr)}),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (punches.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'attendance.day.punch.empty'.tr(),
                      style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: punches.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 8),
                    itemBuilder: (c, idx) {
                      final p = punches[idx];
                      final isCheckIn = p.punchType.toUpperCase() == 'IN' || p.punchType == 'Vào';
                      final deviceOrMethod = p.deviceName?.isNotEmpty == true
                          ? p.deviceName
                          : (p.verificationMethod?.isNotEmpty == true
                              ? p.verificationMethod
                              : (p.siteName?.isNotEmpty == true ? p.siteName : null));

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isCheckIn ? WebPalette.success50Xecfdf5 : WebPalette.neutral100Xeff6ff,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isCheckIn ? Icons.login_rounded : Icons.logout_rounded,
                                size: 18,
                                color: isCheckIn ? WebPalette.success600X059669 : WebPalette.info500,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isCheckIn ? 'attendance.day.punch.in'.tr() : 'attendance.day.punch.out'.tr(),
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                  ),
                                  if (deviceOrMethod != null)
                                    Text(
                                      'attendance.day.punch.method'.tr(args: {'value': deviceOrMethod}),
                                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              p.occurredAt.length > 5 ? _formatTime(p.occurredAt) : p.occurredAt,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: WebPalette.neutral900,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDayMetricTile({
    required String label,
    required String value,
    IconData? icon,
    Color? iconBg,
    Color? iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg ?? WebPalette.success50Xecfdf5,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 16, color: iconColor ?? WebPalette.success600X059669),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: WebPalette.neutral900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineStep({
    required String label,
    required String time,
    String? note,
    bool isAlert = false,
    bool isSuccess = false,
    required bool isLast,
  }) {
    Color dotColor = WebPalette.neutral400;
    Color dotBorder = WebPalette.neutral300;
    if (isAlert) {
      dotColor = WebPalette.warning500Xea580c;
      dotBorder = WebPalette.warning500Xea580c;
    } else if (isSuccess) {
      dotColor = WebPalette.success600X059669;
      dotBorder = WebPalette.success600X059669;
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Dot and vertical line
          SizedBox(
            width: 16,
            child: Column(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: isAlert || isSuccess ? dotColor : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: dotBorder, width: 2),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      color: WebPalette.neutral200,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        label,
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
                      ),
                      if (note != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: isAlert ? WebPalette.warning50Xfff7ed : WebPalette.success50Xecfdf5,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            note,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isAlert ? WebPalette.warning500Xea580c : WebPalette.success600X059669,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    time,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.neutral900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModalInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: WebPalette.neutral500),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
          ),
        ),
      ],
    );
  }
