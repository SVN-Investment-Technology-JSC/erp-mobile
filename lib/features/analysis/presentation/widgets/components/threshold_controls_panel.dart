import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../providers/analysis_provider.dart';
import '../../../../../core/theme/colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ThresholdControlsPanel extends StatelessWidget {
  const ThresholdControlsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AnalysisProvider>();
    final isLocked = provider.isReadingFile;
    final isStartDisabled = provider.isProcessing || provider.isReadingFile || provider.selectedTestingId == null;

    // Field displays map
    final List<Map<String, String>> fields = [
      {'name': 'pstThreshold', 'label': 'widgets.threshold.pst'.tr(), 'placeholder': '0.8'},
      {'name': 'pltThreshold', 'label': 'widgets.threshold.plt'.tr(), 'placeholder': '0.6'},
      {'name': 'thdUThreshold', 'label': 'widgets.threshold.thd_u'.tr(), 'placeholder': '3.0'},
      {'name': 'tddIThreshold', 'label': 'widgets.threshold.tdd_i'.tr(), 'placeholder': '3.0'},
      {'name': 'uThreshold', 'label': 'widgets.threshold.u'.tr(), 'placeholder': '3.0'},
      {'name': 'voltageHarmonicThreshold', 'label': 'widgets.threshold.voltage_harmonic'.tr(), 'placeholder': '1.5'},
      {'name': 'currentHarmonicThreshold', 'label': 'widgets.threshold.current_harmonic'.tr(), 'placeholder': '2.0'},
    ];

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.slate50, AppColors.slate100],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200),
      ),
      padding: const EdgeInsets.all(20),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'widgets.threshold.title'.tr(),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.amber,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'widgets.threshold.subtitle'.tr(),
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.slate600,
                ),
              ),
              const SizedBox(height: 16),

              // Voltage Level
              Text(
                'widgets.threshold.voltage_level'.tr(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.slate600,
                ),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                initialValue: provider.voltageLevel,
                disabledHint: Text(provider.voltageLevel),
                decoration: InputDecoration(
                  fillColor: Colors.white,
                  filled: true,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: const BorderSide(color: AppColors.slate300),
                  ),
                ),
                items: const [
                  DropdownMenuItem(value: '22kV', child: Text('22kV', style: TextStyle(color: AppColors.slate800, fontSize: 13))),
                  DropdownMenuItem(value: '110kV', child: Text('110kV', style: TextStyle(color: AppColors.slate800, fontSize: 13))),
                ],
                onChanged: isLocked ? null : (val) {
                  if (val != null) {
                    provider.setVoltageLevel(val);
                  }
                },
              ),

              const SizedBox(height: 16),

              // Dynamic threshold fields
              ...fields.map((f) {
                final key = f['name']!;
                final label = f['label']!;
                final placeholder = f['placeholder']!;
                
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.slate600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        initialValue: provider.thresholdValues[key] ?? '',
                        key: ValueKey('${provider.voltageLevel}_$key'), // force rebuild textfield when voltage changes
                        style: const TextStyle(color: AppColors.slate800, fontSize: 13),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          hintText: placeholder,
                          fillColor: isLocked ? AppColors.slate100 : Colors.white,
                          filled: true,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: AppColors.slate300),
                          ),
                        ),
                        onChanged: (val) => provider.updateThreshold(key, val),
                        enabled: !isLocked,
                      ),
                    ],
                  ),
                );
              }),

              // Rated Power Pdm
              Text(
                'widgets.threshold.rated_power'.tr(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: AppColors.slate600,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: provider.ratedPower,
                      key: ValueKey(provider.ratedPower), // Rebuild if adjust changes it
                      style: const TextStyle(color: AppColors.slate800, fontSize: 13, fontWeight: FontWeight.bold),
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: '40000000',
                        fillColor: isLocked ? AppColors.slate100 : Colors.white,
                        filled: true,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: AppColors.slate300),
                        ),
                      ),
                      onChanged: provider.setRatedPower,
                      enabled: !isLocked,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.slate300),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(LucideIcons.minus, size: 16, color: AppColors.slate600),
                          onPressed: isLocked ? null : () => provider.adjustRatedPower(-1000000),
                        ),
                        Container(width: 1, height: 24, color: AppColors.slate300),
                        IconButton(
                          icon: const Icon(LucideIcons.plus, size: 16, color: AppColors.slate600),
                          onPressed: isLocked ? null : () => provider.adjustRatedPower(1000000),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Action button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: isStartDisabled ? null : () => provider.runAnalysis(),
                  icon: provider.isProcessing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.zap, size: 18),
                  label: Text(
                    provider.isProcessing ? 'widgets.threshold.analyzing'.tr() : 'widgets.threshold.start'.tr(),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.shade600,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.slate300,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),

              // Feedback messages
              if (provider.processingMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: provider.isSuccessProcessing
                        ? AppColors.emerald50
                        : Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: provider.isSuccessProcessing
                          ? AppColors.emerald200
                          : Colors.red.shade200,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        provider.isSuccessProcessing
                            ? LucideIcons.circleCheck
                            : LucideIcons.circleAlert,
                        color: provider.isSuccessProcessing
                            ? AppColors.emerald700
                            : Colors.red.shade700,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          provider.processingMessage!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: provider.isSuccessProcessing
                                ? AppColors.emerald800
                                : Colors.red.shade800,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),

          // Locked overlay
          if (isLocked)
            Positioned.fill(
              child: Container(
                color: Colors.white.withValues(alpha: 0.85),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: AppColors.amber),
                      SizedBox(height: 12),
                      Text(
                        'widgets.threshold.loading_config'.tr(),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.slate800,
                        ),
                      ),
                      Text(
                        'widgets.threshold.loading_wait'.tr(),
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.slate500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
