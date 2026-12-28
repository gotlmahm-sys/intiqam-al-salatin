part of '../war_management_screen.dart';

extension _WarDialogsPart on _WarManagementScreenState {
  void _showCreateWarDialog() {
    if (!_canCreateWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('هذه العملية مخصصة لمنسقي المملكة وصاحب المملكة فقط.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final titleController = TextEditingController(text: 'معركة المملكة');
    final kingdomController = TextEditingController(text: '750');
    final durationController = TextEditingController(text: '4');
    final updatesController = TextEditingController(text: '4');
    final graceController = TextEditingController(text: '10');
    final instructionsController = TextEditingController(
      text: 'يرجى الالتزام بمواعيد إدخال الجيش',
    );

    var selectedType = WarType.speedupsOnly;
    var selectedCategory = WarCategory.kingdomWar;
    var selectedEntryMode = EntryMode.afterInterval;
    var selectedFrequency = WarSubmissionFrequency.perInterval;
    var selectedFeatureKeys = <String>{
      'player_troops',
      'player_resources',
      'player_speedups',
    };
    var startNow = false;
    var startHourUtc = DateTime.now().toUtc().hour;
    var revealLeadMinutes = 60; // قبل بداية الحرب بساعة
    final revealCustomMinCtrl = TextEditingController(text: '60');
    var selectedResourceScopes = <String>{'top_bar', 'bag', 'boxes'};
    var selectedTroopBranches = <String>{
      'infantry',
      'archers',
      'cavalry',
      'chariots',
    };
    var currentReqFields = Set<String>.from(
      WarCategoryRules.getConfig(selectedCategory).requiredFields,
    );
    var currentOptFields = <String>{
      'army_added',
      'coins',
      'resources',
    }.difference(currentReqFields);
    WarTemplate? selectedTemplate;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إنشاء معركة جديدة'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_templates.isNotEmpty) ...[
                        DropdownButtonFormField<WarTemplate>(
                          decoration: const InputDecoration(
                            labelText: 'استيراد من قالب منسق (اختياري)',
                            border: OutlineInputBorder(),
                          ),
                          initialValue: selectedTemplate,
                          items: _templates.map((t) {
                            return DropdownMenuItem(
                              value: t,
                              child: Text('${t.name} (${t.warType.label})'),
                            );
                          }).toList(),
                          onChanged: (tpl) {
                            if (tpl != null) {
                              setDialogState(() {
                                selectedTemplate = tpl;
                                selectedType = tpl.warType;
                                durationController.text = tpl.durationHours
                                    .toString();
                                updatesController.text = tpl.updateCount
                                    .toString();
                                graceController.text = tpl.graceMinutes
                                    .toString();
                                selectedEntryMode = tpl.entryMode;
                                instructionsController.text =
                                    tpl.playerInstructions;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        key: const Key('new_war_title_input'),
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'عنوان الحرب',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarCategory>(
                        key: const Key('new_war_category_dropdown'),
                        initialValue: selectedCategory,
                        decoration: const InputDecoration(
                          labelText: 'نوع وتصنيف الحرب',
                          border: OutlineInputBorder(),
                        ),
                        items: WarCategory.values.map((cat) {
                          return DropdownMenuItem(
                            value: cat,
                            child: Text(cat.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              selectedCategory = val;
                              currentReqFields = Set<String>.from(
                                WarCategoryRules.getConfig(val).requiredFields,
                              );
                              currentOptFields = {
                                'army_healed',
                                'army_added',
                                'speedups',
                                'coins',
                                'resources',
                              }.difference(currentReqFields);
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color:
                              WarCategoryRules.isRuleConfirmed(selectedCategory)
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFDBEAFE),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color:
                                WarCategoryRules.isRuleConfirmed(
                                  selectedCategory,
                                )
                                ? const Color(0xFF059669)
                                : const Color(0xFF2563EB),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              WarCategoryRules.isRuleConfirmed(selectedCategory)
                                  ? Icons.verified
                                  : Icons.help_outline,
                              size: 16,
                              color:
                                  WarCategoryRules.isRuleConfirmed(
                                    selectedCategory,
                                  )
                                  ? const Color(0xFF065F46)
                                  : const Color(0xFF1E40AF),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    WarCategoryRules.isRuleConfirmed(
                                          selectedCategory,
                                        )
                                        ? 'قاعدة معتمدة ومؤكدة'
                                        : 'قاعدة تحتاج إلى تحديد إضافي',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color:
                                          WarCategoryRules.isRuleConfirmed(
                                            selectedCategory,
                                          )
                                          ? const Color(0xFF065F46)
                                          : const Color(0xFF1E40AF),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    selectedCategory.description,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarType>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'مصدر العلاج والموارد الحاكمة',
                          border: OutlineInputBorder(),
                        ),
                        items: WarType.values.map((t) {
                          return DropdownMenuItem(
                            value: t,
                            child: Text(t.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: const Key('new_war_kingdom_input'),
                        controller: kingdomController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'رقم مملكة الخصم الأولية',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<WarSubmissionFrequency>(
                        key: const Key('new_war_submission_frequency_dropdown'),
                        initialValue: selectedFrequency,
                        decoration: const InputDecoration(
                          labelText: 'توقيت وتكرار طلب بيانات اللاعبين',
                          border: OutlineInputBorder(),
                        ),
                        items: WarSubmissionFrequency.values.map((f) {
                          return DropdownMenuItem(
                            value: f,
                            child: Text(f.label),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedFrequency = val);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'الحقول الإلزامية المطلوبة من اللاعبين:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        children:
                            [
                              ('army_healed', 'الجيش المعالج'),
                              ('army_added', 'الجيش المضاف'),
                              ('speedups', 'التسريعات'),
                              ('coins', 'العملات'),
                              ('resources', 'الموارد'),
                            ].map((fld) {
                              final isReq = currentReqFields.contains(fld.$1);
                              return FilterChip(
                                label: Text(fld.$2),
                                selected: isReq,
                                selectedColor: AppColors.primaryBronze
                                    .withValues(alpha: 0.16),
                                onSelected: (selected) {
                                  setDialogState(() {
                                    if (selected) {
                                      currentReqFields.add(fld.$1);
                                      currentOptFields.remove(fld.$1);
                                    } else {
                                      currentReqFields.remove(fld.$1);
                                      currentOptFields.add(fld.$1);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                      ),
                      const SizedBox(height: 10),
                      // الميزات المعتمدة للحرب من Feature Registry
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'الميزات المعتمدة للحرب:',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: UnifiedFeatureService.instance.specs
                            .where((s) => s.featureKey != 'game_uid')
                            .map((s) {
                              final selected = selectedFeatureKeys.contains(
                                s.featureKey,
                              );
                              return FilterChip(
                                key: Key('war_feature_chip_${s.featureKey}'),
                                label: Text(
                                  s.displayName,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: selected,
                                onSelected: (val) {
                                  setDialogState(() {
                                    if (val) {
                                      selectedFeatureKeys.add(s.featureKey);
                                    } else if (selectedFeatureKeys.length > 1) {
                                      selectedFeatureKeys.remove(s.featureKey);
                                    }
                                  });
                                },
                              );
                            })
                            .toList(),
                      ),
                      const SizedBox(height: 10),
                      if (selectedFeatureKeys.contains('player_troops')) ...[
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'تفرعات الجيش المعتمدة:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final t in const [
                              ('infantry', 'مشاة'),
                              ('archers', 'رماة'),
                              ('cavalry', 'فرسان'),
                              ('chariots', 'عربات'),
                            ])
                              FilterChip(
                                label: Text(
                                  t.$2,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: selectedTroopBranches.contains(t.$1),
                                onSelected: (v) {
                                  setDialogState(() {
                                    if (v) {
                                      selectedTroopBranches.add(t.$1);
                                    } else {
                                      selectedTroopBranches.remove(t.$1);
                                    }
                                  });
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (selectedFeatureKeys.contains('player_resources')) ...[
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'تفرعات الموارد المطلوبة:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final r in const [
                              ('top_bar', 'الشريط العلوي'),
                              ('bag', 'الحقيبة'),
                              ('boxes', 'الصناديق'),
                            ])
                              FilterChip(
                                label: Text(
                                  r.$2,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: selectedResourceScopes.contains(r.$1),
                                onSelected: (v) {
                                  setDialogState(() {
                                    if (v) {
                                      selectedResourceScopes.add(r.$1);
                                    } else {
                                      selectedResourceScopes.remove(r.$1);
                                    }
                                  });
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      // بداية الحرب: تبدأ الآن أو إدخال ساعة GMT
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            key: const Key('war_start_now_chip'),
                            label: const Text(
                              'تبدأ الآن',
                              style: TextStyle(fontSize: 11),
                            ),
                            selected: startNow,
                            onSelected: (_) =>
                                setDialogState(() => startNow = true),
                          ),
                          ChoiceChip(
                            key: const Key('war_start_gmt_chip'),
                            label: const Text(
                              'إدخال ساعة (GMT)',
                              style: TextStyle(fontSize: 11),
                            ),
                            selected: !startNow,
                            onSelected: (_) =>
                                setDialogState(() => startNow = false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // وقت البداية (GMT) وميعاد ظهور جداول الحرب للاعبين بالدقائق/الساعات
                      Row(
                        children: [
                          if (!startNow)
                            Expanded(
                              child: DropdownButtonFormField<int>(
                                key: const Key('war_start_gmt_dropdown'),
                                initialValue: startHourUtc,
                                decoration: const InputDecoration(
                                  labelText: 'بداية الحرب (GMT)',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: List.generate(
                                  24,
                                  (h) => DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00 GMT',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                                onChanged: (v) {
                                  if (v != null) {
                                    setDialogState(() => startHourUtc = v);
                                  }
                                },
                              ),
                            ),
                          if (!startNow) const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              key: const Key('war_tables_reveal_minutes_input'),
                              controller: revealCustomMinCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'ظهور الجداول قبل البداية (دقائق)',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              onChanged: (v) {
                                final parsed = int.tryParse(v.trim());
                                if (parsed != null && parsed >= 0) {
                                  revealLeadMinutes = parsed;
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: instructionsController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'تعليمات المنسق للمشاركين',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        key: const Key('pre_creation_summary_card'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.teal.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.teal),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.analytics_outlined,
                                  color: Colors.tealAccent,
                                  size: 16,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'ملخص تخطيط الحرب التلقائي قبل الإنشاء:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: Colors.tealAccent,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '• وقت البداية: ${WarStatsEngine.formatDateShort(DateTime.now())}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• وقت النهاية المحسوب: بعد ${durationController.text} ساعات (${WarStatsEngine.formatDateShort(DateTime.now().add(Duration(hours: int.tryParse(durationController.text.trim()) ?? 4)))})',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• الفترات الإحصائية: ${updatesController.text} فترات (مدة كل فترة ${((int.tryParse(durationController.text.trim()) ?? 4) * 60 / (int.tryParse(updatesController.text.trim()) ?? 4)).toStringAsFixed(0)} دقيقة)',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• فترة السماح الإضافية: ${graceController.text} دقيقة بعد نهاية كل فترة',
                              style: const TextStyle(fontSize: 11),
                            ),
                            Text(
                              '• الحقول الإلزامية: ${currentReqFields.map((k) => WarCategoryRules.fieldLabel(k)).join(', ')}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.primaryBronze,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('war_create_clear_fields_btn'),
                    onPressed: () {
                      setDialogState(() {
                        durationController.text = '0';
                        updatesController.text = '0';
                        graceController.text = '0';
                        kingdomController.text = '0';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text(
                      'مسح الكميات',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    key: const Key('confirm_create_war_btn'),
                    onPressed: () async {
                      final activeKd = ActiveKingdomService.instance;
                      final currentUid =
                          SupabaseAuthService.instance.currentSession.userId;
                      final nowUtc = DateTime.now().toUtc();
                      final durHours =
                          int.tryParse(durationController.text.trim()) ?? 4;
                      final startUtc = startNow
                          ? nowUtc
                          : DateTime.utc(
                              nowUtc.year,
                              nowUtc.month,
                              nowUtc.day,
                              startHourUtc,
                            );
                      final leadMin =
                          int.tryParse(revealCustomMinCtrl.text.trim()) ??
                          revealLeadMinutes;
                      final revealUtc = startUtc.subtract(
                        Duration(minutes: leadMin),
                      );
                      final newWar = WarEntity(
                        id: 'war_${DateTime.now().millisecondsSinceEpoch}',
                        title: titleController.text.trim().isEmpty
                            ? 'معركة المملكة'
                            : titleController.text.trim(),
                        warType: selectedType,
                        category: selectedCategory,
                        status: WarStatus.active,
                        kingdomNumber: activeKd.activeKingdomNumber,
                        kingdomId: activeKd.activeKingdomId,
                        coordinatorId: currentUid.isNotEmpty
                            ? currentUid
                            : 'coordinator_admin',
                        opponentKingdomNumber:
                            int.tryParse(kingdomController.text.trim()) ?? 750,
                        startTime: startUtc,
                        endTime: startUtc.add(Duration(hours: durHours)),
                        durationHours: durHours,
                        updateCount:
                            int.tryParse(updatesController.text.trim()) ?? 4,
                        graceMinutes:
                            int.tryParse(graceController.text.trim()) ?? 10,
                        entryMode: selectedEntryMode,
                        coordinatorInstructions: instructionsController.text
                            .trim(),
                        templateId: selectedTemplate?.id,
                        requiredFields: currentReqFields.toList(),
                        optionalFields: currentOptFields.toList(),
                        submissionFrequency: selectedFrequency,
                        tablesRevealAtUtc: revealUtc,
                        featureKeys: selectedFeatureKeys.toList(),
                        requiredInputsSpec: {
                          'troop_branches': selectedTroopBranches.toList(),
                          'resource_scopes': selectedResourceScopes.toList(),
                        },
                      );

                      if (startNow) {
                        UnifiedWarService.instance.captureBaselineSnapshot(
                          warId: newWar.id,
                          userId: currentUid.isEmpty
                              ? 'coordinator'
                              : currentUid,
                          kingdomNumber: activeKd.activeKingdomNumber ?? 1205,
                        );
                      }

                      try {
                        await _repository.saveWar(
                          newWar,

                          kingdomNumber: _effectiveKingdomNumber,
                          requireOnlineConfirmation: true,
                        );
                      } on OnlineFirstSyncException catch (_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'تنبيه: لا يوجد اتصال بالخادم؛ تم حفظ المعركة كمسودة محلية فقط.',
                              ),
                              backgroundColor: Colors.orange,
                            ),
                          );
                        }
                      }
                      await _repository.generateDefaultIntervals(newWar);

                      // تهيئة أهداف ومعالم افتراضية بحسب تصنيف الحرب
                      final nowMs = DateTime.now().millisecondsSinceEpoch;
                      if (selectedCategory == WarCategory.palaceWar ||
                          selectedCategory == WarCategory.kingdomWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_palace_atk_$nowMs',
                            warId: newWar.id,
                            name: 'هجوم القصر الملكي',
                            type: ObjectiveType.palace,
                            role: ObjectiveRole.attack,
                            status: ObjectiveStatus.active,
                            instructions: 'التركيز على تفريغ تعزيزات الخصم وكسر التحصينات',
                            createdAt: DateTime.now(),
                          ),
                        );
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_palace_def_$nowMs',
                            warId: newWar.id,
                            name: 'دفاع القصر وتثبيت الحامية',
                            type: ObjectiveType.palace,
                            role: ObjectiveRole.defense,
                            status: ObjectiveStatus.active,
                            instructions: 'إرسال المشاة والدفاع وتثبيت الحصون',
                            createdAt: DateTime.now(),
                          ),
                        );
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_light_e_$nowMs',
                            warId: newWar.id,
                            name: 'منارة القصر الشرقية',
                            type: ObjectiveType.lighthouse,
                            role: ObjectiveRole.rally,
                            status: ObjectiveStatus.contested,
                            instructions:
                                'السيطرة على المنارة لتقليل ضرر قذاف العدو',
                            createdAt: DateTime.now(),
                          ),
                        );
                      } else if (selectedCategory == WarCategory.pyramidWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_pyramid_$nowMs',
                            warId: newWar.id,
                            name: 'هرم القوة العظمى',
                            type: ObjectiveType.pyramidTarget,
                            role: ObjectiveRole.attack,
                            status: ObjectiveStatus.active,
                            instructions: 'السيطرة على قلب الهرم وجمع النقاط',
                            createdAt: DateTime.now(),
                          ),
                        );
                      } else if (selectedCategory == WarCategory.relicsWar) {
                        await _repository.saveObjective(
                          WarBuildingObjective(
                            id: 'obj_${newWar.id}_relic_$nowMs',
                            warId: newWar.id,
                            name: 'الآثار القديمة المقدسة',
                            type: ObjectiveType.relicTarget,
                            role: ObjectiveRole.rally,
                            status: ObjectiveStatus.active,
                            instructions: 'حشد القوات لاحتلال الآثار',
                            createdAt: DateTime.now(),
                          ),
                        );
                      }

                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        _selectedWar = newWar;
                        await _loadAllData();
                      }
                    },
                    child: const Text('إنشاء وتوليد الفترات'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddParticipantDialog() {
    if (_selectedWar == null) return;
    if (!_canManageParticipants) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('غير مصرح لك بإضافة أو تعديل مشاركي الحرب.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final nameController = TextEditingController();
    final aliasController = TextEditingController();
    final uidController = TextEditingController();
    double? armyValue, speedupValue, coinsValue, resValue, budgetPctValue;
    String? accountId, selectedUid;
    var isExternal = false;

    showDialog(
      context: context,
      builder: (ctx) {
        String? errorMessage;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إضافة مشارك وتثبيت لقطة الميزانية'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'بيانات المشارك ورصيد الميزانية',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('participant_clear_fields_btn'),
                            onPressed: () {
                              setDialogState(() {
                                armyValue = speedupValue = coinsValue =
                                    resValue = budgetPctValue = null;
                                aliasController.clear();
                                errorMessage = null;
                              });
                            },
                            icon: const Icon(Icons.refresh, size: 14),
                            label: const Text(
                              'تصفير الأرقام',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton.icon(
                            key: const Key('participant_suggest_snapshot_btn'),
                            onPressed: () async {
                              final records =
                                  await LocalCoordinatorArmyRepository()
                                      .getAllRecords(
                                        kingdomNumber:
                                            _selectedWar!.kingdomNumber,
                                      );
                              if (records.isEmpty) return;
                              final rec = records.first;
                              setDialogState(() {
                                nameController.text = rec.castleName;
                                uidController.text = rec.playerUid;
                                armyValue = rec.troops.totalTroops.toDouble();
                                errorMessage =
                                    'مقترح من لقطة الجيش المشتركة: ${rec.castleName}';
                              });
                            },
                            icon: const Icon(Icons.auto_fix_high, size: 14),
                            label: const Text(
                              'اقتراح من لقطة الجيش',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (errorMessage != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(8),
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: Colors.red.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: Colors.redAccent),
                          ),
                          child: Text(
                            errorMessage!,
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      if (DemoModeConfig.isEnabled)
                        TextButton.icon(
                          icon: const Icon(Icons.group_outlined, size: 18),
                          label: const Text('اختيار لاعب من المملكة'),
                          onPressed: () async {
                            final n = await chooseDemoPlayer(context);
                            if (n == null || !context.mounted) return;
                            final players = await DemoDataSeedService.roster();
                            if (!context.mounted) return;
                            setDialogState(() {
                              accountId = players[n - 1].userId;
                              selectedUid = DemoDataSeedService.uidFor(n);
                              uidController.text = selectedUid!;
                              nameController.text = players[n - 1].name;
                              armyValue = speedupValue = coinsValue = resValue =
                                  budgetPctValue = null;
                              isExternal = false;
                            });
                          },
                        ),
                      TextFormField(
                        key: const Key('participant_name_input'),
                        controller: nameController,
                        decoration: const InputDecoration(
                          labelText: 'اسم اللاعب / القلعة (الاسم الحقيقي)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('participant_custom_alias_input'),
                        controller: aliasController,
                        decoration: const InputDecoration(
                          labelText: 'الاسم التكتيكي المخصص (اسم مستعار للحرب - اختياري)',
                          hintText: 'يظهر للعامة والخصوم لحماية هوية اللاعب التكتيكية',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        key: const Key('participant_uid_input'),
                        controller: uidController,
                        decoration: const InputDecoration(
                          labelText: 'معرف اللاعب (UID)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      UnifiedQuantityField(
                        label: 'جيش البداية',
                        enableUnitSelector: true,
                        value: armyValue,
                        onChanged: (x) => setDialogState(() => armyValue = x),
                      ),
                      const SizedBox(height: 8),
                      UnifiedQuantityField(
                        label: 'نسبة المشاركة (%)',
                        enableUnitSelector: false,
                        value: budgetPctValue,
                        onChanged: (x) =>
                            setDialogState(() => budgetPctValue = x),
                      ),
                      const SizedBox(height: 8),
                      UnifiedQuantityField(
                        label: 'ساعات التسريع',
                        enableUnitSelector: true,
                        value: speedupValue,
                        onChanged: (x) =>
                            setDialogState(() => speedupValue = x),
                      ),
                      const SizedBox(height: 8),
                      UnifiedQuantityField(
                        label: 'العملات',
                        enableUnitSelector: true,
                        value: coinsValue,
                        onChanged: (x) => setDialogState(() => coinsValue = x),
                      ),
                      const SizedBox(height: 8),
                      UnifiedQuantityField(
                        label: 'الموارد الأولية (مليون)',
                        enableUnitSelector: true,
                        value: resValue,
                        onChanged: (x) => setDialogState(() => resValue = x),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        title: const Text('لاعب خارجي (تعزيز حليف)'),
                        subtitle: const Text(
                          'فصل بياناته عن إحصائية المملكة الأساسية',
                        ),
                        value: isExternal,
                        onChanged: (val) =>
                            setDialogState(() => isExternal = val),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    key: const Key('confirm_add_participant_btn'),
                    onPressed: () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) {
                        setDialogState(
                          () =>
                              errorMessage = 'يرجى إدخال اسم اللاعب أو القلعة.',
                        );
                        return;
                      }

                      final rawUid = uidController.text.trim();
                      if (DemoModeConfig.isEnabled &&
                          !isExternal &&
                          rawUid == 'DEMO-1001') {
                        accountId = 'demo_player';
                        selectedUid = rawUid;
                      }
                      final targetUid =
                          !isExternal &&
                              selectedUid == rawUid &&
                              accountId != null
                          ? accountId!
                          : rawUid.isEmpty
                          ? 'uid_${DateTime.now().millisecondsSinceEpoch}'
                          : rawUid;

                      // 1. التحقق من عدم التكرار بالمعرف
                      if (_participants.any(
                        (p) =>
                            p.playerId.toLowerCase() == targetUid.toLowerCase(),
                      )) {
                        setDialogState(() {
                          errorMessage =
                              'اللاعب ذو المعرف ($targetUid) مضاف بالفعل إلى هذه المعركة!\nلا يمكن تكرار إضافة نفس اللاعب منعاً لمضاعفة احتساب الجيش والاستهلاك.';
                        });
                        return;
                      }

                      // 2. التحقق من عدم التكرار بالاسم
                      if (_participants.any(
                        (p) => p.playerName.toLowerCase() == name.toLowerCase(),
                      )) {
                        setDialogState(() {
                          errorMessage =
                              'يوجد لاعب مسجل بنفس الاسم ($name) في هذه المعركة!';
                        });
                        return;
                      }

                      final army = armyValue?.toInt(),
                          budget = budgetPctValue,
                          spd = speedupValue,
                          coins = coinsValue,
                          res = resValue;
                      if (army == null ||
                          budget == null ||
                          spd == null ||
                          coins == null ||
                          res == null ||
                          army != armyValue ||
                          budget > 100) {
                        setDialogState(
                          () => errorMessage = 'أدخل جميع الكميات بوضوح، والجيش عددًا صحيحًا والنسبة من 0 إلى 100.',
                        );
                        return;
                      }
                      if (army < 0 ||
                          budget < 0 ||
                          spd < 0 ||
                          coins < 0 ||
                          res < 0) {
                        setDialogState(
                          () => errorMessage = 'لا يُسمح بإدخال قيم سالبة في لقطة الجيش أو الميزانية.',
                        );
                        return;
                      }

                      final alias = aliasController.text.trim();
                      final part = WarParticipant(
                        id: 'part_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        playerId: targetUid,
                        playerName: name,
                        baselineArmy: army,
                        participationBudgetPct: budget,
                        lockedBaselineSpeedups: spd,
                        lockedBaselineCoins: coins,
                        lockedBaselineResources: res,
                        isExternal: isExternal,
                        customAlias: alias.isNotEmpty ? alias : null,
                      );

                      await _repository.saveParticipant(part);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('حفظ وإضافة المشارك'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddEntryDialog(WarInterval interval, WarParticipant participant) {
    final currentUserId = SupabaseAuthService.instance.currentSession.userId;
    final isSelf =
        currentUserId.isNotEmpty &&
        (participant.playerId == currentUserId ||
            participant.playerName ==
                SupabaseAuthService.instance.currentSession.displayName);
    final canInput =
        isSelf ||
        RBACAuthorityManager.canInputOnBehalf(
          role: _currentRole,
          assistantPermissions: _assistantPermissions,
        );

    if (!canInput && _currentRole == AppRole.player) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'لا يمكنك تسجيل بيانات نيابة عن لاعب آخر دون صلاحية تفويض صريحة.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final healedController = TextEditingController(),
        addedController = TextEditingController(),
        speedupsController = TextEditingController(),
        coinsController = TextEditingController(),
        resController = TextEditingController();
    var isCoordinatorOverride = false;
    final reasonController = TextEditingController();

    // التحقق هل نحن في الموعد أم متأخر
    final now = DateTime.now();
    var defaultSource = EntrySource.onTime;
    if (now.isAfter(interval.graceCloseTime)) {
      defaultSource = EntrySource.late;
    }
    final war = _selectedWar;
    final reqFields = war?.requiredFields ?? ['army_healed', 'speedups'];
    final optFields =
        war?.optionalFields ?? ['army_added', 'coins', 'resources'];
    final isCoordinator =
        _currentRole == AppRole.coordinator ||
        _currentRole == AppRole.kingdomOwner ||
        _currentRole == AppRole.owner;

    bool showField(String key) {
      if (isCoordinator) return true;
      return reqFields.contains(key) || optFields.contains(key);
    }

    bool isFieldRequired(String key) => reqFields.contains(key);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: Text(
                  'إدخال فترة #${interval.intervalNumber} - ${participant.playerName}',
                ),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: defaultSource == EntrySource.onTime
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              defaultSource == EntrySource.onTime
                                  ? Icons.check_circle_outline
                                  : Icons.alarm,
                              color: defaultSource == EntrySource.onTime
                                  ? Colors.green
                                  : Colors.orange,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'الحالة الزمنية: ${defaultSource.label}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: defaultSource == EntrySource.onTime
                                    ? Colors.green
                                    : Colors.orange,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (showField('army_healed')) ...[
                        TextFormField(
                          controller: healedController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الجيش المعالج${isFieldRequired('army_healed') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('army_added')) ...[
                        TextFormField(
                          controller: addedController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الجيش المضاف (تدريب/تعزيز)${isFieldRequired('army_added') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('speedups') || showField('coins')) ...[
                        Row(
                          children: [
                            if (showField('speedups'))
                              Expanded(
                                child: TextFormField(
                                  controller: speedupsController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText:
                                        'التسريعات (ساعة)${isFieldRequired('speedups') ? ' * (إلزامي)' : ' (اختياري)'}',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            if (showField('speedups') && showField('coins'))
                              const SizedBox(width: 8),
                            if (showField('coins'))
                              Expanded(
                                child: TextFormField(
                                  controller: coinsController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    labelText:
                                        'العملات${isFieldRequired('coins') ? ' * (إلزامي)' : ' (اختياري)'}',
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (showField('resources')) ...[
                        TextFormField(
                          controller: resController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                'الموارد المستهلكة (مليون)${isFieldRequired('resources') ? ' * (إلزامي)' : ' (اختياري)'}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      SwitchListTile(
                        title: const Text('تعديل بديل بواسطة المنسق'),
                        value: isCoordinatorOverride,
                        onChanged: (val) =>
                            setDialogState(() => isCoordinatorOverride = val),
                      ),
                      if (isCoordinatorOverride) ...[
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: reasonController,
                          decoration: const InputDecoration(
                            labelText: 'سبب التعديل والتوثيق',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton.icon(
                    key: const Key('entry_clear_fields_btn'),
                    onPressed: () {
                      setDialogState(() {
                        healedController.text = '0';
                        addedController.text = '0';
                        speedupsController.text = '0';
                        coinsController.text = '0';
                        resController.text = '0';
                      });
                    },
                    icon: const Icon(Icons.refresh, size: 14),
                    label: const Text(
                      'تصفير الأرقام',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      if (isFieldRequired('army_healed') &&
                          healedController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل الجيش المعالج إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('speedups') &&
                          speedupsController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل التسريعات إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('coins') &&
                          coinsController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل العملات إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }
                      if (isFieldRequired('resources') &&
                          resController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('حقل الموارد إلزامي'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                        return;
                      }

                      final source = isCoordinatorOverride
                          ? EntrySource.coordinatorOverride
                          : defaultSource;

                      final isApprover =
                          _canReviewAndApprove || isCoordinatorOverride;
                      final currentUid =
                          SupabaseAuthService.instance.currentSession.userId;
                      final entry = WarEntry(
                        id: 'entry_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        intervalId: interval.id,
                        playerId: participant.playerId,
                        intervalNumber: interval.intervalNumber,
                        recordedAt: DateTime.now(),
                        entrySource: source,
                        armyHealed:
                            int.tryParse(healedController.text.trim()) ?? 0,
                        armyAdded:
                            int.tryParse(addedController.text.trim()) ?? 0,
                        speedupsUsed:
                            double.tryParse(speedupsController.text.trim()) ??
                            0.0,
                        coinsUsed:
                            double.tryParse(coinsController.text.trim()) ?? 0.0,
                        resourcesUsed:
                            double.tryParse(resController.text.trim()) ?? 0.0,
                        overrideReason: isCoordinatorOverride
                            ? reasonController.text.trim()
                            : null,
                        coordinatorId: isCoordinatorOverride
                            ? _selectedWar!.coordinatorId
                            : null,
                        isApproved: isApprover,
                        approvedBy: isApprover ? currentUid : null,
                        approvedAt: isApprover ? DateTime.now().toUtc() : null,
                        syncStatus: isApprover
                            ? EntrySyncStatus.authoritativeApproved
                            : EntrySyncStatus.synced,
                      );

                      await _repository.saveEntry(entry);

                      // تسجيل لقطة تدقيق إذا كان تعديل منسق
                      if (isCoordinatorOverride) {
                        final audit = CoordinatorAuditLog(
                          id: 'log_${DateTime.now().millisecondsSinceEpoch}',
                          warId: _selectedWar!.id,
                          coordinatorId: _selectedWar!.coordinatorId,
                          action:
                              'إدخال بديل للفترة #${interval.intervalNumber}',
                          targetPlayerId: participant.playerId,
                          fieldChanged: 'healed / speedups',
                          oldValue: 'لا يوجد أو سابق',
                          newValue: 'علاج ${entry.armyHealed}',
                          reason: reasonController.text.trim().isEmpty
                              ? 'إدخال نيابة عن اللاعب'
                              : reasonController.text.trim(),
                          timestamp: DateTime.now(),
                        );
                        await _repository.logCoordinatorAction(audit);
                      }

                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('حفظ الإدخال'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showAddOpponentDialog() {
    if (_selectedWar == null) return;
    if (!_canManageOpponents) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('غير مصرح لك بإضافة أو تعديل ممالك الخصوم.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final kdController = TextEditingController(text: '751');
    final leaderController = TextEditingController(text: 'قائد الحلف المعادي');
    final tagController = TextEditingController(text: 'WAR');
    var infantry = 5;
    var archers = 5;
    var cavalry = 5;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('إضافة مملكة خصم'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: kdController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'رقم المملكة (#)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: leaderController,
                        decoration: const InputDecoration(
                          labelText: 'اسم قائد الخصم أو القلعة',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: tagController,
                        decoration: const InputDecoration(
                          labelText: 'رمز الحلف أو التحالف',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'الخاصيات الأولية (0 إلى 5، إجمالي أقصى 15):',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Text('مشاة'),
                              DropdownButton<int>(
                                value: infantry,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => infantry = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('رماة'),
                              DropdownButton<int>(
                                value: archers,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => archers = v ?? 5),
                              ),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('فرسان'),
                              DropdownButton<int>(
                                value: cavalry,
                                items: [0, 1, 2, 3, 4, 5]
                                    .map(
                                      (i) => DropdownMenuItem(
                                        value: i,
                                        child: Text('$i'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setDialogState(() => cavalry = v ?? 5),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      final opp = WarOpponentKingdom(
                        id: 'opp_${DateTime.now().millisecondsSinceEpoch}',
                        warId: _selectedWar!.id,
                        kingdomNumber:
                            int.tryParse(kdController.text.trim()) ?? 751,
                        leaderName: leaderController.text.trim(),
                        allianceTag: tagController.text.trim(),
                        initialTraits: OpponentTraits(
                          infantry: infantry,
                          archers: archers,
                          cavalry: cavalry,
                        ),
                        currentTraits: OpponentTraits(
                          infantry: infantry,
                          archers: archers,
                          cavalry: cavalry,
                        ),
                      );

                      await _repository.saveOpponent(opp);
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                      }
                      if (mounted) {
                        await _loadWarDetails(_selectedWar!.id);
                      }
                    },
                    child: const Text('حفظ الخصم'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showWarScheduleDialog() async {
    final kingdomId =
        ActiveKingdomService.instance.activeKingdomId ?? 'kd_default';
    var schedules = _schedules.isNotEmpty
        ? _schedules
        : await _repository.getWarSchedules(kingdomId: kingdomId);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.calendar_month,
                      color: Colors.lightBlueAccent,
                      size: 22,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'جدول مواعيد حروب المملكة',
                      style: TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ],
                ),
                if (_canCreateWar)
                  ElevatedButton.icon(
                    key: const Key('add_war_schedule_btn'),
                    onPressed: () => _showAddScheduleDialog(ctx, () async {
                      final updated = await _repository.getWarSchedules(
                        kingdomId: kingdomId,
                      );
                      if (mounted) _rebuild(() => _schedules = updated);
                      setDialogState(() => schedules = updated);
                    }),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('إضافة موعد'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryBronze,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                  ),
              ],
            ),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Colors.blueAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          color: Colors.lightBlueAccent,
                          size: 18,
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'المواعيد تُحفظ بتوقيت GMT عالمياً وتُحوّل تلقائياً لتوقيت جهازك لمنع تداخل الأحداث.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: schedules.isEmpty
                        ? const Center(
                            child: Text(
                              'لا توجد مواعيد حروب دورية مجدولة حالياً.\nاضغط على "إضافة موعد" لجدولة معركة جديدة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 14,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: schedules.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final s = schedules[i];
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F1520),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: s.isActive
                                        ? Colors.amber.withValues(alpha: 0.4)
                                        : Colors.white12,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: Colors.amber
                                                      .withValues(alpha: 0.2),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  s.dayNameArabic,
                                                  style: const TextStyle(
                                                    color: Colors.amber,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  s.title,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.withValues(
                                              alpha: 0.2,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            s.recurrence.label,
                                            style: const TextStyle(
                                              color: Colors.lightBlueAccent,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                        if (_canCreateWar)
                                          IconButton(
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              color: Colors.redAccent,
                                              size: 18,
                                            ),
                                            tooltip: 'حذف الموعد',
                                            onPressed: () async {
                                              await _repository
                                                  .deleteWarSchedule(s.id);
                                              final updated = await _repository
                                                  .getWarSchedules(
                                                    kingdomId: kingdomId,
                                                  );
                                              if (mounted) {
                                                _rebuild(
                                                  () => _schedules = updated,
                                                );
                                              }
                                              setDialogState(
                                                () => schedules = updated,
                                              );
                                            },
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.schedule,
                                          color: Colors.white54,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${s.formattedUtcTime} | ${s.formattedLocalTime}',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          'المدة: ${s.durationHours} س',
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'نوع الحرب: ${s.warType.label}',
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 11,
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
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إغلاق',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddScheduleDialog(
    BuildContext parentContext,
    VoidCallback onSaved,
  ) {
    final titleController = TextEditingController(
      text: 'معركة السبت الأسبوعية',
    );
    final kingdomId =
        ActiveKingdomService.instance.activeKingdomId ?? 'kd_default';
    WarType selectedType = WarType.speedupsOnly;
    WarRecurrence selectedRecurrence = WarRecurrence.weekly;
    int selectedDay = 6; // السبت
    int startHourUtc = 18; // 18:00 GMT
    int startMinuteUtc = 0;
    int durationHours = 2;
    String? errorMessage;

    showDialog(
      context: parentContext,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: const Color(0xFF1A2035),
            title: const Text(
              'إضافة موعد حرب مجدول',
              style: TextStyle(color: Colors.white),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (errorMessage != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                  TextField(
                    key: const Key('schedule_title_input'),
                    controller: titleController,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(
                      labelText: 'عنوان الموعد',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: selectedDay,
                    decoration: const InputDecoration(
                      labelText: 'اليوم الأسبوعي',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: const [
                      DropdownMenuItem(value: 6, child: Text('السبت')),
                      DropdownMenuItem(value: 5, child: Text('الجمعة')),
                      DropdownMenuItem(value: 4, child: Text('الخميس')),
                      DropdownMenuItem(value: 3, child: Text('الأربعاء')),
                      DropdownMenuItem(value: 2, child: Text('الثلاثاء')),
                      DropdownMenuItem(value: 1, child: Text('الإثنين')),
                      DropdownMenuItem(value: 7, child: Text('الأحد')),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedDay = v ?? 6),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<WarRecurrence>(
                    initialValue: selectedRecurrence,
                    decoration: const InputDecoration(
                      labelText: 'التكرار',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: WarRecurrence.values
                        .map(
                          (r) =>
                              DropdownMenuItem(value: r, child: Text(r.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => selectedRecurrence = v ?? WarRecurrence.weekly,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<WarType>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'نوع الحرب',
                      labelStyle: TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Color(0xFF0A0E1A),
                      border: OutlineInputBorder(),
                    ),
                    dropdownColor: const Color(0xFF1A2035),
                    style: const TextStyle(color: Colors.white),
                    items: WarType.values
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        )
                        .toList(),
                    onChanged: (v) => setDialogState(
                      () => selectedType = v ?? WarType.speedupsOnly,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: startHourUtc,
                          decoration: const InputDecoration(
                            labelText: 'ساعة البدء (GMT)',
                            labelStyle: TextStyle(color: Colors.white54),
                            filled: true,
                            fillColor: Color(0xFF0A0E1A),
                            border: OutlineInputBorder(),
                          ),
                          dropdownColor: const Color(0xFF1A2035),
                          style: const TextStyle(color: Colors.white),
                          items: List.generate(
                            24,
                            (h) => DropdownMenuItem(
                              value: h,
                              child: Text('$h:00 GMT'),
                            ),
                          ),
                          onChanged: (v) =>
                              setDialogState(() => startHourUtc = v ?? 18),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: durationHours,
                          decoration: const InputDecoration(
                            labelText: 'المدة (ساعات)',
                            labelStyle: TextStyle(color: Colors.white54),
                            filled: true,
                            fillColor: Color(0xFF0A0E1A),
                            border: OutlineInputBorder(),
                          ),
                          dropdownColor: const Color(0xFF1A2035),
                          style: const TextStyle(color: Colors.white),
                          items: [1, 2, 3, 4, 6, 8, 12, 24]
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text('$d ساعات'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setDialogState(() => durationHours = v ?? 2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(
                  'إلغاء',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
              ElevatedButton(
                key: const Key('confirm_add_schedule_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBronze,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final title = titleController.text.trim();
                  if (title.isEmpty) {
                    setDialogState(
                      () => errorMessage = 'يرجى إدخال عنوان للموعد المجدول.',
                    );
                    return;
                  }

                  final newSchedule = KingdomWarSchedule(
                    id: 'sched_${DateTime.now().millisecondsSinceEpoch}',
                    kingdomId: kingdomId,
                    title: title,
                    warType: selectedType,
                    recurrence: selectedRecurrence,
                    dayOfWeek: selectedDay,
                    startHourUtc: startHourUtc,
                    startMinuteUtc: startMinuteUtc,
                    durationHours: durationHours,
                    createdAt: DateTime.now().toUtc(),
                    updatedAt: DateTime.now().toUtc(),
                  );

                  // فحص التداخل ومنع التصادم (Clash Detection)
                  final existing = await _repository.getWarSchedules(
                    kingdomId: kingdomId,
                  );
                  final clash = existing.cast<KingdomWarSchedule?>().firstWhere(
                    (s) => s != null && s.hasClashWith(newSchedule),
                    orElse: () => null,
                  );

                  if (clash != null) {
                    setDialogState(() {
                      errorMessage =
                          'تعارض في المواعيد! يوجد تداخل زمني مع الموعد "${clash.title}" في نفس اليوم (${clash.dayNameArabic} ${clash.formattedUtcTime} لمدة ${clash.durationHours} س).';
                    });
                    return;
                  }

                  await _repository.saveWarSchedule(newSchedule);
                  onSaved();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text(
                  'حفظ الموعد',
                  style: TextStyle(color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _triggerEnemyMarch(WarOpponentKingdom opp) async {
    if (!_canManageOpponents || opp.marchStatus == MarchStatus.marching) return;
    final updated = opp.changeMarch(
      now: DateTime.now().toUtc(),
      actor: SupabaseAuthService.instance.currentSession.userId,
      seconds: _selectedWar!.marchDefaultMinutes * 60,
    );
    await _repository.saveOpponent(updated);
    if (mounted) await _loadWarDetails(opp.warId);
  }

  Future<void> _stopEnemyMarch(
    WarOpponentKingdom opp,
    MarchStatus finalStatus,
  ) async {
    if (!_canManageOpponents || opp.marchStatus != MarchStatus.marching) return;
    final updated = opp.changeMarch(
      now: DateTime.now().toUtc(),
      actor: SupabaseAuthService.instance.currentSession.userId,
      stop: finalStatus,
    );
    await _repository.saveOpponent(updated);
    if (mounted) await _loadWarDetails(opp.warId);
  }

  void _consumeOpponentTrait(WarOpponentKingdom opp, String troopType) async {
    if (!_canManageOpponents) return;
    var cur = opp.currentTraits;
    if (troopType == 'infantry' && cur.infantry > 0) {
      cur = cur.copyWith(infantry: cur.infantry - 1);
    } else if (troopType == 'archers' && cur.archers > 0) {
      cur = cur.copyWith(archers: cur.archers - 1);
    } else if (troopType == 'cavalry' && cur.cavalry > 0) {
      cur = cur.copyWith(cavalry: cur.cavalry - 1);
    }

    final updated = WarOpponentKingdom(
      id: opp.id,
      warId: opp.warId,
      kingdomNumber: opp.kingdomNumber,
      leaderName: opp.leaderName,
      allianceTag: opp.allianceTag,
      initialTraits: opp.initialTraits,
      currentTraits: cur,
      estimates:opp.estimates,marchHistory: opp.marchHistory,
      marchStatus: opp.marchStatus,
      marchDurationSeconds: opp.marchDurationSeconds,
      marchStartTime: opp.marchStartTime,
      marchArrivalTime: opp.marchArrivalTime,
      coordinatorNotes: opp.coordinatorNotes,
    );

    await _repository.saveOpponent(updated);
    await _loadWarDetails(_selectedWar!.id);
  }

  void _saveCurrentAsTemplate() async {
    if (_selectedWar == null) return;
    if (!_canFreezeWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حفظ القوالب التكتيكية مخصص لمنسقي المملكة فقط.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }
    final nameController = TextEditingController(
      text: 'قالب ${_selectedWar!.title}',
    );

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حفظ إعدادات الحرب الحالية كقالب'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'اسم القالب',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () async {
                final tpl = WarTemplate(
                  id: 'tpl_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameController.text.trim().isEmpty
                      ? 'قالب عام'
                      : nameController.text.trim(),
                  warType: _selectedWar!.warType,
                  durationHours: _selectedWar!.durationHours,
                  updateCount: _selectedWar!.updateCount,
                  graceMinutes: _selectedWar!.graceMinutes,
                  entryMode: _selectedWar!.entryMode,
                  playerInstructions: _selectedWar!.coordinatorInstructions,
                  createdAt: DateTime.now(),
                );

                await _repository.saveTemplate(tpl);
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
                if (!mounted) return;
                await _loadAllData();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ القالب بنجاح')),
                );
              },
              child: const Text('حفظ القالب'),
            ),
          ],
        ),
      ),
    );
  }

  void _updateWarStatus(WarStatus newStatus) async {
    if (_selectedWar == null) return;
    if (!_canFreezeWar) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'غير مصرح لك بتجميد المعركة أو تغيير حالتها. هذه العملية مخصصة لمنسقي المملكة فقط.',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // منع الحركات العشوائية لدورة الحياة
    final updated = _selectedWar!.copyWith(status: newStatus);
    await _repository.saveWar(updated, kingdomNumber: _effectiveKingdomNumber);
    _rebuild(() => _selectedWar = updated);
    await _loadAllData();
  }
}
