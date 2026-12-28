part of '../war_management_screen.dart';

extension _WarObjectivesAndOpponentsPart on _WarManagementScreenState {
  Future<void> _seedDefaultObjectivesForCurrentWar() async {
    if (_selectedWar == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cat = _selectedWar!.category;

    if (cat == WarCategory.palaceWar || cat == WarCategory.kingdomWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_palace_atk_$nowMs',
          warId: _selectedWar!.id,
          name: 'هجوم القصر الملكي',
          type: ObjectiveType.palace,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'تنسيق ضربات الخصم وكسر تحصينات القصر',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_palace_def_$nowMs',
          warId: _selectedWar!.id,
          name: 'دفاع القصر وتثبيت الحامية',
          type: ObjectiveType.palace,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'تثبيت المشاة والدفاع وتناوب الحاميات',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_light_e_$nowMs',
          warId: _selectedWar!.id,
          name: 'منارة القصر الشرقية',
          type: ObjectiveType.lighthouse,
          role: ObjectiveRole.rally,
          status: ObjectiveStatus.contested,
          instructions: 'السيطرة على المنارة لتقليل ضرر قذاف العدو',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_throne_$nowMs',
          warId: _selectedWar!.id,
          name: 'عرش السلاطين المركزي',
          type: ObjectiveType.throne,
          role: ObjectiveRole.support,
          status: ObjectiveStatus.active,
          instructions: 'حماية وتأمين العرش للسيطرة النهائية',
          createdAt: DateTime.now(),
        ),
      );
    } else if (cat == WarCategory.pyramidWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_pyramid_$nowMs',
          warId: _selectedWar!.id,
          name: 'هرم القوة العظمى',
          type: ObjectiveType.pyramidTarget,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'السيطرة على قلب الهرم وجمع النقاط',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_pyramid_g_$nowMs',
          warId: _selectedWar!.id,
          name: 'حامية بوابة الهرم',
          type: ObjectiveType.pyramidTarget,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'صد مسيرات الخصوم ومنع اختراق البوابة',
          createdAt: DateTime.now(),
        ),
      );
    } else if (cat == WarCategory.relicsWar) {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_relic_$nowMs',
          warId: _selectedWar!.id,
          name: 'الآثار القديمة المقدسة',
          type: ObjectiveType.relicTarget,
          role: ObjectiveRole.rally,
          status: ObjectiveStatus.active,
          instructions: 'حشد القوات لاحتلال الآثار',
          createdAt: DateTime.now(),
        ),
      );
    } else {
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_obj1_$nowMs',
          warId: _selectedWar!.id,
          name: 'الهدف الاستراتيجي الأول (هجوم)',
          type: ObjectiveType.custom,
          role: ObjectiveRole.attack,
          status: ObjectiveStatus.active,
          instructions: 'حشد القوات لضرب نقاط الخصم',
          createdAt: DateTime.now(),
        ),
      );
      await _repository.saveObjective(
        WarBuildingObjective(
          id: 'obj_${_selectedWar!.id}_obj2_$nowMs',
          warId: _selectedWar!.id,
          name: 'الموقع الدفاعي الثاني (حماية)',
          type: ObjectiveType.custom,
          role: ObjectiveRole.defense,
          status: ObjectiveStatus.active,
          instructions: 'تأمين وتعزيز التحصينات',
          createdAt: DateTime.now(),
        ),
      );
    }

    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تمت تهيئة أهداف المعالم والقصر الافتراضية بنجاح.'),
          backgroundColor: AppColors.statusSuccess,
        ),
      );
    }
  }

  void _showAssignPlayerDialog(WarBuildingObjective objective) {
    if (_participants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'يرجى إضافة مشاركين في تبويب المشاركين أولاً قبل التكليف.',
          ),
        ),
      );
      return;
    }
    String selectedPlayerId = _participants.first.playerId;
    ObjectiveRole selectedRole = objective.role;
    final notesController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تكليف لاعب في: ${objective.name}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedPlayerId,
                    decoration: const InputDecoration(
                      labelText: 'اختيار اللاعب',
                      border: OutlineInputBorder(),
                    ),
                    items: _participants
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.playerId,
                            child: Text(p.playerName),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedPlayerId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'المهمة / الدور الميداني',
                      border: OutlineInputBorder(),
                    ),
                    items: ObjectiveRole.values
                        .map(
                          (r) =>
                              DropdownMenuItem(value: r, child: Text(r.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedRole = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات وتكليفات تكتيكية',
                      border: OutlineInputBorder(),
                    ),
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
                  final nowMs = DateTime.now().millisecondsSinceEpoch;
                  final p = _participants.firstWhere(
                    (item) => item.playerId == selectedPlayerId,
                    orElse: () => WarParticipant(
                      id: '',
                      warId: objective.warId,
                      playerId: selectedPlayerId,
                      playerName: selectedPlayerId,
                      baselineArmy: 0,
                    ),
                  );
                  final assignment = PlayerObjectiveAssignment(
                    id: 'assign_${objective.id}_${selectedPlayerId}_$nowMs',
                    warId: objective.warId,
                    objectiveId: objective.id,
                    playerId: selectedPlayerId,
                    playerName: p.playerName,
                    assignedRole: selectedRole,
                    assignedBy:
                        _selectedWar?.coordinatorId ?? _currentRole.name,
                    assignedAt: DateTime.now(),
                    playerGroup: notesController.text.trim().isEmpty
                        ? null
                        : notesController.text.trim(),
                  );
                  await _repository.assignPlayerToObjective(assignment);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم تكليف اللاعب بنجاح.'),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  }
                },
                child: const Text('حفظ التكليف'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showReassignPlayerDialog(PlayerObjectiveAssignment assignment) {
    if (_objectives.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('يجب أن يتوفر أكثر من هدف لإعادة التعيين والنقل.'),
        ),
      );
      return;
    }
    final otherObjectives = _objectives
        .where((o) => o.id != assignment.objectiveId)
        .toList();
    WarBuildingObjective selectedTarget = otherObjectives.first;
    ObjectiveRole selectedRole = assignment.assignedRole;
    final reasonController = TextEditingController(
      text: 'نقل تكتيكي لموازنة الدفاع والهجوم',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('إعادة تعيين / نقل اللاعب لهدف آخر'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اللاعب: ${assignment.playerId}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<WarBuildingObjective>(
                    initialValue: selectedTarget,
                    decoration: const InputDecoration(
                      labelText: 'المبنى / الهدف الجديد',
                      border: OutlineInputBorder(),
                    ),
                    items: otherObjectives
                        .map(
                          (o) =>
                              DropdownMenuItem(value: o, child: Text(o.name)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() {
                          selectedTarget = v;
                          selectedRole = v.role;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ObjectiveRole>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'الدور في الهدف الجديد',
                      border: OutlineInputBorder(),
                    ),
                    items: ObjectiveRole.values
                        .map(
                          (r) =>
                              DropdownMenuItem(value: r, child: Text(r.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedRole = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'سبب إعادة التعيين (إلزامي للتدقيق)',
                      border: OutlineInputBorder(),
                    ),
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
                  final reason = reasonController.text.trim();
                  if (reason.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'سبب إعادة التعيين إلزامي لتوثيق حركة اللاعب في سجل التدقيق.',
                        ),
                      ),
                    );
                    return;
                  }
                  final actor =
                      _selectedWar?.coordinatorId ?? _currentRole.name;
                  await _repository.reassignPlayerObjective(
                    assignmentId: assignment.id,
                    newObjectiveId: selectedTarget.id,
                    newRole: selectedRole,
                    reassignedBy: actor,
                    reason: reason,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'تمت إعادة تعيين اللاعب وتوثيق الحركة في سجل التدقيق بنجاح.',
                        ),
                        backgroundColor: AppColors.statusSuccess,
                      ),
                    );
                  }
                },
                child: const Text('تأكيد النقل'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _unassignPlayer(PlayerObjectiveAssignment assignment) async {
    final actor = _selectedWar?.coordinatorId ?? _currentRole.name;
    final closed = assignment.closeAssignment(
      at: DateTime.now().toUtc(),
      reason: 'إنهاء التكليف يدوياً بواسطة المنسق ($actor)',
    );
    await _repository.assignPlayerToObjective(closed);
    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إنهاء تكليف اللاعب بنجاح وتوثيقه في السجل.'),
        ),
      );
    }
  }

  void _showUpdateObjectiveStatusDialog(WarBuildingObjective objective) {
    ObjectiveStatus status = objective.status;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text('تحديث حالة ${objective.name}'),
            content: DropdownButtonFormField<ObjectiveStatus>(
              initialValue: status,
              decoration: const InputDecoration(
                labelText: 'الحالة الميدانية',
                border: OutlineInputBorder(),
              ),
              items: ObjectiveStatus.values
                  .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setDialogState(() => status = v);
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final updated = objective.copyWith(status: status);
                  await _repository.saveObjective(updated);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted && _selectedWar != null) {
                    await _loadWarDetails(_selectedWar!.id);
                  }
                },
                child: const Text('تحديث'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteObjective(WarBuildingObjective obj) async {
    await _repository.deleteObjective(obj.id);
    if (mounted && _selectedWar != null) {
      await _loadWarDetails(_selectedWar!.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حذف الهدف بنجاح.')));
    }
  }

  // 4. Objectives & Palace Buildings Tab
  Widget _buildObjectivesTab() {
    if (_selectedWar == null) {
      return const Center(
        child: Text(
          'يرجى اختيار أو إنشاء معركة لإدارة المباني والأهداف التكتيكية.',
          style: TextStyle(color: Colors.white60),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _canManageOpponents
          ? FloatingActionButton.extended(
              key: const Key('add_objective_inner_fab'),
              icon: const Icon(Icons.add_location_alt),
              label: const Text('إضافة هدف'),
              onPressed: _showAddObjectiveDialog,
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // Header Banner with Category & Role Guidance
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkSurface
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.primaryBronze.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.castle,
                      color: AppColors.primaryGold,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'أهداف ومعالم ${_selectedWar!.category.label}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color:
                            WarCategoryRules.isRuleConfirmed(
                              _selectedWar!.category,
                            )
                            ? Colors.teal.withValues(alpha: 0.25)
                            : Colors.amber.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color:
                              WarCategoryRules.isRuleConfirmed(
                                _selectedWar!.category,
                              )
                              ? Colors.teal
                              : Colors.amber,
                        ),
                      ),
                      child: Text(
                        WarCategoryRules.isRuleConfirmed(_selectedWar!.category)
                            ? 'قواعد معتمدة'
                            : 'تحتاج تحديد',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color:
                              WarCategoryRules.isRuleConfirmed(
                                _selectedWar!.category,
                              )
                              ? Colors.tealAccent
                              : Colors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  _selectedWar!.category.description,
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 8),
                const Text(
                  'توزيع أدوار القصر والمعالم: هجوم، دفاع، حشود، تعزيز، وإسناد، مع تعيين المنسقين وتوثيق حركة التكليفات في سجل التدقيق دون طمس السجل التاريخي.',
                  style: TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (_objectives.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.castle_outlined,
                    size: 48,
                    color: Colors.white38,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'لم يتم تعيين مبانٍ أو أهداف تكتيكية لهذه المعركة بعد',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'يمكنك توليد الأهداف الافتراضية المناسبة لنوع الحرب بضغطة واحدة، أو إضافة أهداف مخصصة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                  const SizedBox(height: 14),
                  if (_canManageOpponents)
                    ElevatedButton.icon(
                      key: const Key('seed_default_objectives_btn'),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('تهيئة أهداف ومعالم الحرب تلقائياً'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryGold,
                        foregroundColor: Colors.black87,
                      ),
                      onPressed: _seedDefaultObjectivesForCurrentWar,
                    ),
                ],
              ),
            ),
          ] else ...[
            ..._objectives.map((obj) => _buildObjectiveCard(obj)),
          ],
        ],
      ),
    );
  }

  Widget _buildObjectiveCard(WarBuildingObjective obj) {
    final activeAssignments = _assignments
        .where((a) => a.objectiveId == obj.id && a.isActive)
        .toList();

    Color roleColor;
    IconData roleIcon;
    switch (obj.role) {
      case ObjectiveRole.attack:
        roleColor = Colors.redAccent;
        roleIcon = Icons.gavel;
        break;
      case ObjectiveRole.defense:
        roleColor = Colors.blueAccent;
        roleIcon = Icons.shield;
        break;
      case ObjectiveRole.rally:
        roleColor = Colors.orangeAccent;
        roleIcon = Icons.group_work;
        break;
      case ObjectiveRole.reinforce:
        roleColor = Colors.greenAccent;
        roleIcon = Icons.security;
        break;
      case ObjectiveRole.support:
        roleColor = Colors.purpleAccent;
        roleIcon = Icons.healing;
        break;
    }

    Color statusColor;
    switch (obj.status) {
      case ObjectiveStatus.idle:
        statusColor = Colors.blueGrey;
        break;
      case ObjectiveStatus.active:
        statusColor = Colors.teal;
        break;
      case ObjectiveStatus.contested:
        statusColor = Colors.orange;
        break;
      case ObjectiveStatus.secured:
        statusColor = Colors.green;
        break;
      case ObjectiveStatus.lost:
        statusColor = Colors.red;
        break;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: roleColor.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: roleColor.withValues(alpha: 0.2),
                  child: Icon(roleIcon, color: roleColor, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        obj.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: roleColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: roleColor, width: 0.8),
                            ),
                            child: Text(
                              obj.role.label,
                              style: TextStyle(
                                color: roleColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: statusColor,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              obj.status.label,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          if (obj.targetKingdomNumber != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              'المملكة #${obj.targetKingdomNumber}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (_canManageOpponents) ...[
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (action) {
                      if (action == 'status') {
                        _showUpdateObjectiveStatusDialog(obj);
                      } else if (action == 'delete') {
                        _deleteObjective(obj);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'status',
                        child: Row(
                          children: [
                            Icon(Icons.flag, size: 16),
                            SizedBox(width: 8),
                            Text('تحديث الحالة الميدانية'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete,
                              color: Colors.redAccent,
                              size: 16,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'حذف الهدف',
                              style: TextStyle(color: Colors.redAccent),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            if (obj.instructions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'تعليمات الهدف: ${obj.instructions}',
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ),
            ],
            const Divider(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'اللاعبون المكلفون (${activeAssignments.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                if (_canManageParticipants)
                  TextButton.icon(
                    onPressed: () => _showAssignPlayerDialog(obj),
                    icon: const Icon(Icons.person_add, size: 14),
                    label: const Text(
                      'تكليف لاعب',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
              ],
            ),
            if (activeAssignments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'لا يوجد لاعبون مكلفون بهذا الهدف حالياً.',
                  style: TextStyle(fontSize: 11, color: Colors.white38),
                ),
              )
            else
              ...activeAssignments.map((a) {
                final participant = _participants.firstWhere(
                  (p) => p.playerId == a.playerId,
                  orElse: () => WarParticipant(
                    id: '',
                    warId: a.warId,
                    playerId: a.playerId,
                    playerName: a.playerName,
                    baselineArmy: 0,
                  ),
                );
                return Container(
                  margin: const EdgeInsets.only(top: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.person, size: 16, color: Colors.white60),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${participant.playerName} (${a.assignedRole.label})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (a.playerGroup != null)
                        Text(
                          '${a.playerGroup} ',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white54,
                          ),
                        ),
                      if (_canManageParticipants) ...[
                        IconButton(
                          icon: const Icon(
                            Icons.swap_horiz,
                            size: 16,
                            color: Colors.amber,
                          ),
                          tooltip:
                              'إعادة تعيين / نقل لمبنى آخر (مع توثيق السبب)',
                          onPressed: () => _showReassignPlayerDialog(a),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close,
                            size: 16,
                            color: Colors.redAccent,
                          ),
                          tooltip: 'إنهاء التكليف',
                          onPressed: () => _unassignPlayer(a),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  // 5. Opponents Tab
  Widget _buildOpponentsTab() {
    return Scaffold(
      body: _opponents.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(12),
              children: [
                OpponentTacticalAlertsCard(
                  warId: _selectedWar?.id ?? 'default_war',
                  opponents: _opponents,
                  canManage: _canManageOpponents,
                ),
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 64,
                        color: Colors.grey,
                      ),
                      const SizedBox(height: 12),
                      const Text('لا توجد ممالك خصوم مسجلة لهذه الحرب'),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _showAddOpponentDialog,
                        child: const Text('إضافة مملكة خصم جديدة'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const Key('empty_open_rally_timer_btn'),
                        icon: const Icon(Icons.timer, color: Colors.amber),
                        label: const Text('فتح عداد الحشود التنازلي التكتيكي'),
                        onPressed: () {
                          final warId = _selectedWar?.id ?? 'default_war';
                          final kNum = _selectedWar?.kingdomNumber ?? 1205;
                          final uid = SupabaseAuthService
                              .instance
                              .currentSession
                              .userId;
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text(
                                    'المسيرات والحشود الحية (UTC)',
                                  ),
                                ),
                                body: ListView(
                                  padding: const EdgeInsets.all(16),
                                  children: [
                                    WarMarchCountdownWidget(
                                      warId: warId,
                                      kingdomNumber: kNum,
                                      currentUserId: uid.isEmpty
                                          ? 'coordinator'
                                          : uid,
                                      currentUserName: 'المنسق',
                                      isManager: _canManageOpponents,
                                      allowCreate: _canManageOpponents,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _opponents.length + 2,
              itemBuilder: (ctx, i) {
                if (i == 0) {
                  return OpponentTacticalAlertsCard(
                    warId: _selectedWar?.id ?? 'default_war',
                    opponents: _opponents,
                    canManage: _canManageOpponents,
                  );
                }
                if (i == 1) {
                  return Card(
                    key: const Key('rally_countdown_banner_card'),
                    color: Colors.amber.withValues(alpha: 0.12),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: const Icon(
                        Icons.timer,
                        color: Colors.amber,
                        size: 28,
                      ),
                      title: const Text(
                        'عداد الحشود التنازلي التكتيكي المباشر',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: const Text(
                        'متابعة تنازلية بدقة الثواني لحشود الخصوم مع +/- وتنبيهات الألوان',
                      ),
                      trailing: ElevatedButton(
                        key: const Key('open_rally_timer_action_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.amber,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () {
                          final warId = _selectedWar?.id ?? 'default_war';
                          final kNum = _selectedWar?.kingdomNumber ?? 1205;
                          final uid = SupabaseAuthService
                              .instance
                              .currentSession
                              .userId;
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text(
                                    'المسيرات والحشود الحية (UTC)',
                                  ),
                                ),
                                body: ListView(
                                  padding: const EdgeInsets.all(16),
                                  children: [
                                    WarMarchCountdownWidget(
                                      warId: warId,
                                      kingdomNumber: kNum,
                                      currentUserId: uid.isEmpty
                                          ? 'coordinator'
                                          : uid,
                                      currentUserName: 'المنسق',
                                      isManager: _canManageOpponents,
                                      allowCreate: _canManageOpponents,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('فتح العداد'),
                      ),
                    ),
                  );
                }
                final opp = _opponents[i - 2];
                final isMarching = opp.marchStatus == MarchStatus.marching;
                var countdownText = '00:00';
                if (isMarching && opp.marchArrivalTime != null) {
                  final diff = opp.marchArrivalTime!
                      .difference(DateTime.now())
                      .inSeconds;
                  countdownText = diff <= 0
                      ? 'بانتظار التأكيد'
                      : WarStatsEngine.formatSecondsToCountdown(diff);
                }

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'مملكة #${opp.kingdomNumber} - ${opp.leaderName} [${opp.allianceTag ?? ''}]',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            Chip(
                              label: Text(opp.marchStatus.label),
                              backgroundColor: isMarching
                                  ? Colors.red.withValues(alpha: 0.2)
                                  : Colors.grey.withValues(alpha: 0.2),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // خاصيات الخصم الثلاث
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _buildTraitButton(
                              opp,
                              'مشاة',
                              opp.currentTraits.infantry,
                              () => _consumeOpponentTrait(opp, 'infantry'),
                            ),
                            _buildTraitButton(
                              opp,
                              'رماة',
                              opp.currentTraits.archers,
                              () => _consumeOpponentTrait(opp, 'archers'),
                            ),
                            _buildTraitButton(
                              opp,
                              'فرسان',
                              opp.currentTraits.cavalry,
                              () => _consumeOpponentTrait(opp, 'cavalry'),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        // تتبع مسيرة الخصم
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Icon(
                              Icons.directions_run,
                              color: Colors.redAccent,
                            ),
                            const SizedBox(width: 8),
                            if (isMarching) ...[
                              Text(
                                'المسيرة • $countdownText',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.redAccent,
                                ),
                              ),

                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.teal,
                                ),
                                onPressed: !_canManageOpponents
                                    ? null
                                    : () => _stopEnemyMarch(
                                        opp,
                                        MarchStatus.arrived,
                                      ),
                                child: const Text('وصلت الهدف'),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: !_canManageOpponents
                                    ? null
                                    : () => _stopEnemyMarch(
                                        opp,
                                        MarchStatus.recalled,
                                      ),
                                child: const Text('عادت'),
                              ),
                            ] else ...[
                              const Text('لا توجد مسيرة نشطة حالياً'),

                              ElevatedButton.icon(
                                icon: const Icon(Icons.timer),
                                label: Text(
                                  'إطلاق مسيرة (${_selectedWar!.marchDefaultMinutes} د)',
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.redAccent,
                                ),
                                onPressed: !_canManageOpponents
                                    ? null
                                    : () => _triggerEnemyMarch(opp),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: _canManageOpponents
          ? FloatingActionButton(
              key: const Key('add_opponent_fab'),
              onPressed: _showAddOpponentDialog,
              tooltip: 'إضافة خصم',
              child: const Icon(Icons.add_moderator),
            )
          : null,
    );
  }
}
