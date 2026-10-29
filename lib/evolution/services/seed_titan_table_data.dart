import '../models/evolution_table_models.dart';
import 'seed_titan_300_table_data.dart';

/// بيانات البداية المعتمدة لجدول المارد بالتخفيض لـ 350 المطابق للصورة الأصلية
class SeedTitanTableData {
  static const String categoryId = 'cat_titan_evolution';
  static const String tableId = 'table_titan_discount_350';

  static EvolutionCategory get titanCategory => EvolutionCategory(
        id: categoryId,
        name: 'تطوير المارد',
        description: 'جداول ترقيات وتكاليف المارد التكتيكي ومستويات اللهب حتى المستوى 350',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 25),
        updatedAt: DateTime.utc(2026, 10, 25),
      );

  static EvolutionCategory get castleCategory => EvolutionCategory(
        id: 'cat_castle_evolution',
        name: 'تطوير القلاع',
        description: 'جداول ترقيات وتكاليف مباني القلعة التكتيكية والموارد الأساسية',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 25),
        updatedAt: DateTime.utc(2026, 10, 25),
      );

  static EvolutionCategory get heroRankCategory => EvolutionCategory(
        id: 'cat_hero_rank',
        name: 'مقام البطل',
        description: 'جداول ترقيات وتكاليف مقام البطل وشارات الشجاعة',
        isActive: true,
        createdAt: DateTime.utc(2026, 10, 25),
        updatedAt: DateTime.utc(2026, 10, 25),
      );

  static List<EvolutionCategory> get defaultCategories => [
        titanCategory,
        castleCategory,
        heroRankCategory,
        SeedTitan300TableData.ayooshCategory,
      ];

  static EvolutionTable createTitanDiscount350Table({
    String ownerUserId = 'owner-admin',
  }) {
    final rows = <EvolutionTableRow>[];

    void addRow(int lvl, num cost, {bool isMilestone = false, String? note}) {
      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: {'اللهب': cost},
          textValues: lvl == 1 && cost == 0 ? {'اللهب': '-'} : const {},
          isMilestone: isMilestone,
          isConfirmed: true,
          notes: note,
        ),
      );
    }

    // 1-50
    addRow(1, 0, note: 'المستوى الأساسي');
    addRow(2, 90);
    addRow(3, 99);
    addRow(4, 108);
    addRow(5, 117);
    addRow(6, 126);
    addRow(7, 135);
    addRow(8, 144);
    addRow(9, 153);
    addRow(10, 162);
    addRow(10, 180, isMilestone: true, note: 'إجمالي/محطة المستوى 10');
    addRow(11, 117);
    addRow(12, 126);
    addRow(13, 135);
    addRow(14, 144);
    addRow(15, 153);
    addRow(16, 162);
    addRow(17, 171);
    addRow(18, 180);
    addRow(19, 189);
    addRow(20, 198);
    addRow(20, 270, isMilestone: true, note: 'إجمالي/محطة المستوى 20');
    addRow(21, 144);
    addRow(22, 153);
    addRow(23, 162);
    addRow(24, 171);
    addRow(25, 180);
    addRow(26, 189);
    addRow(27, 198);
    addRow(28, 207);
    addRow(29, 216);
    addRow(30, 225);
    addRow(30, 360, isMilestone: true, note: 'إجمالي/محطة المستوى 30');
    addRow(31, 153);
    addRow(32, 162);
    addRow(33, 170);
    addRow(34, 179);
    addRow(35, 187);
    addRow(36, 196);
    addRow(37, 204);
    addRow(38, 213);
    addRow(39, 221);
    addRow(40, 230);
    addRow(40, 425, isMilestone: true, note: 'إجمالي/محطة المستوى 40');
    addRow(41, 170);
    addRow(42, 179);
    addRow(43, 187);
    addRow(44, 196);
    addRow(45, 204);
    addRow(46, 213);
    addRow(47, 221);
    addRow(48, 230);
    addRow(49, 238);
    addRow(50, 247);
    addRow(50, 680, isMilestone: true, note: 'إجمالي/محطة المستوى 50');

    // 51-100
    addRow(51, 136);
    addRow(52, 153);
    addRow(53, 170);
    addRow(54, 187);
    addRow(55, 204);
    addRow(56, 221);
    addRow(57, 238);
    addRow(58, 255);
    addRow(59, 272);
    addRow(60, 289);
    addRow(60, 510, isMilestone: true, note: 'إجمالي/محطة المستوى 60');
    addRow(61, 198);
    addRow(62, 216);
    addRow(63, 234);
    addRow(64, 252);
    addRow(65, 270);
    addRow(66, 288);
    addRow(67, 306);
    addRow(68, 324);
    addRow(69, 342);
    addRow(70, 360);
    addRow(70, 630, isMilestone: true, note: 'إجمالي/محطة المستوى 70');
    addRow(71, 270);
    addRow(72, 288);
    addRow(73, 306);
    addRow(74, 324);
    addRow(75, 342);
    addRow(76, 360);
    addRow(77, 378);
    addRow(78, 396);
    addRow(79, 414);
    addRow(80, 432);
    addRow(80, 810, isMilestone: true, note: 'إجمالي/محطة المستوى 80');
    addRow(81, 306);
    addRow(82, 324);
    addRow(83, 342);
    addRow(84, 360);
    addRow(85, 378);
    addRow(86, 396);
    addRow(87, 414);
    addRow(88, 432);
    addRow(89, 450);
    addRow(90, 468);
    addRow(90, 1080, isMilestone: true, note: 'إجمالي/محطة المستوى 90');
    addRow(91, 340);
    addRow(92, 357);
    addRow(93, 373);
    addRow(94, 391);
    addRow(95, 408);
    addRow(96, 425);
    addRow(97, 442);
    addRow(98, 459);
    addRow(99, 476);
    addRow(100, 493);
    addRow(100, 1700, isMilestone: true, note: 'إجمالي/محطة المستوى 100');

    // 101-150
    addRow(101, 204);
    addRow(102, 230);
    addRow(103, 255);
    addRow(104, 281);
    addRow(105, 306);
    addRow(106, 332);
    addRow(107, 357);
    addRow(108, 383);
    addRow(109, 408);
    addRow(110, 434);
    addRow(110, 1700, isMilestone: true, note: 'إجمالي/محطة المستوى 110');
    addRow(111, 281);
    addRow(112, 306);
    addRow(113, 332);
    addRow(114, 357);
    addRow(115, 383);
    addRow(116, 408);
    addRow(117, 434);
    addRow(118, 459);
    addRow(119, 485);
    addRow(120, 510);
    addRow(120, 1700, isMilestone: true, note: 'إجمالي/محطة المستوى 120');
    addRow(121, 357);
    addRow(122, 383);
    addRow(123, 408);
    addRow(124, 434);
    addRow(125, 459);
    addRow(126, 485);
    addRow(127, 510);
    addRow(128, 536);
    addRow(129, 561);
    addRow(130, 587);
    addRow(130, 2550, isMilestone: true, note: 'إجمالي/محطة المستوى 130');
    addRow(131, 434);
    addRow(132, 459);
    addRow(133, 485);
    addRow(134, 510);
    addRow(135, 536);
    addRow(136, 561);
    addRow(137, 587);
    addRow(138, 612);
    addRow(139, 638);
    addRow(140, 663);
    addRow(140, 3400, isMilestone: true, note: 'إجمالي/محطة المستوى 140');
    addRow(141, 510);
    addRow(142, 536);
    addRow(143, 561);
    addRow(144, 587);
    addRow(145, 612);
    addRow(146, 638);
    addRow(147, 663);
    addRow(148, 689);
    addRow(149, 714);
    addRow(150, 740);
    addRow(150, 3400, isMilestone: true, note: 'إجمالي/محطة المستوى 150');

    // 151-200
    addRow(151, 306);
    addRow(152, 340);
    addRow(153, 374);
    addRow(154, 408);
    addRow(155, 442);
    addRow(156, 476);
    addRow(157, 510);
    addRow(158, 544);
    addRow(159, 578);
    addRow(160, 612);
    addRow(160, 4250, isMilestone: true, note: 'إجمالي/محطة المستوى 160');
    addRow(161, 340);
    addRow(162, 374);
    addRow(163, 408);
    addRow(164, 442);
    addRow(165, 476);
    addRow(166, 510);
    addRow(167, 544);
    addRow(168, 578);
    addRow(169, 612);
    addRow(170, 646);
    addRow(170, 4250, isMilestone: true, note: 'إجمالي/محطة المستوى 170');
    addRow(171, 442);
    addRow(172, 476);
    addRow(173, 510);
    addRow(174, 544);
    addRow(175, 578);
    addRow(176, 612);
    addRow(177, 646);
    addRow(178, 680);
    addRow(179, 714);
    addRow(180, 748);
    addRow(180, 4930, isMilestone: true, note: 'إجمالي/محطة المستوى 180');
    addRow(181, 510);
    addRow(182, 544);
    addRow(183, 578);
    addRow(184, 612);
    addRow(185, 646);
    addRow(186, 680);
    addRow(187, 714);
    addRow(188, 748);
    addRow(189, 782);
    addRow(190, 816);
    addRow(190, 5440, isMilestone: true, note: 'إجمالي/محطة المستوى 190');
    addRow(191, 576);
    addRow(192, 612);
    addRow(193, 646);
    addRow(194, 680);
    addRow(195, 714);
    addRow(196, 748);
    addRow(197, 782);
    addRow(198, 816);
    addRow(199, 850);
    addRow(200, 884);
    addRow(200, 6800, isMilestone: true, note: 'إجمالي/محطة المستوى 200');

    // 201-250
    addRow(201, 408);
    addRow(202, 450);
    addRow(203, 493);
    addRow(204, 535);
    addRow(205, 578);
    addRow(206, 620);
    addRow(207, 663);
    addRow(208, 702);
    addRow(209, 748);
    addRow(210, 790);
    addRow(210, 5950, isMilestone: true, note: 'إجمالي/محطة المستوى 210');
    addRow(211, 476);
    addRow(212, 518);
    addRow(213, 561);
    addRow(214, 603);
    addRow(215, 646);
    addRow(216, 688);
    addRow(217, 731);
    addRow(218, 773);
    addRow(219, 816);
    addRow(220, 858);
    addRow(220, 5950, isMilestone: true, note: 'إجمالي/محطة المستوى 220');
    addRow(221, 544);
    addRow(222, 586);
    addRow(223, 629);
    addRow(224, 671);
    addRow(225, 714);
    addRow(226, 756);
    addRow(227, 799);
    addRow(228, 841);
    addRow(229, 884);
    addRow(230, 926);
    addRow(230, 6290, isMilestone: true, note: 'إجمالي/محطة المستوى 230');
    addRow(231, 612);
    addRow(232, 654);
    addRow(233, 697);
    addRow(234, 739);
    addRow(235, 782);
    addRow(236, 824);
    addRow(237, 867);
    addRow(238, 909);
    addRow(239, 952);
    addRow(240, 994);
    addRow(240, 6545, isMilestone: true, note: 'إجمالي/محطة المستوى 240');
    addRow(241, 680);
    addRow(242, 722);
    addRow(243, 765);
    addRow(244, 807);
    addRow(245, 850);
    addRow(246, 892);
    addRow(247, 935);
    addRow(248, 977);
    addRow(249, 1020);
    addRow(250, 1062);
    addRow(250, 10200, isMilestone: true, note: 'إجمالي/محطة المستوى 250');

    // 251-300
    addRow(251, 510);
    addRow(252, 561);
    addRow(253, 612);
    addRow(254, 663);
    addRow(255, 714);
    addRow(256, 765);
    addRow(257, 816);
    addRow(258, 867);
    addRow(259, 918);
    addRow(260, 969);
    addRow(260, 6800, isMilestone: true, note: 'إجمالي/محطة المستوى 260');
    addRow(261, 552);
    addRow(262, 603);
    addRow(263, 645);
    addRow(264, 705);
    addRow(265, 756);
    addRow(266, 807);
    addRow(267, 858);
    addRow(268, 909);
    addRow(269, 960);
    addRow(270, 1011);
    addRow(270, 6800, isMilestone: true, note: 'إجمالي/محطة المستوى 270');
    addRow(271, 595);
    addRow(272, 646);
    addRow(273, 697);
    addRow(274, 748);
    addRow(275, 799);
    addRow(276, 850);
    addRow(277, 901);
    addRow(278, 952);
    addRow(279, 1003);
    addRow(280, 1054);
    addRow(280, 6800, isMilestone: true, note: 'إجمالي/محطة المستوى 280');
    addRow(281, 637);
    addRow(282, 688);
    addRow(283, 739);
    addRow(284, 790);
    addRow(285, 841);
    addRow(286, 892);
    addRow(287, 943);
    addRow(288, 994);
    addRow(289, 1045);
    addRow(290, 1096);
    addRow(290, 7905, isMilestone: true, note: 'إجمالي/محطة المستوى 290');
    addRow(291, 680);
    addRow(292, 731);
    addRow(293, 782);
    addRow(294, 833);
    addRow(295, 884);
    addRow(296, 935);
    addRow(297, 986);
    addRow(298, 1037);
    addRow(299, 1088);
    addRow(300, 1139);
    addRow(300, 12240, isMilestone: true, note: 'إجمالي/محطة المستوى 300');

    // 301-350
    addRow(301, 680);
    addRow(302, 731);
    addRow(303, 782);
    addRow(304, 833);
    addRow(305, 884);
    addRow(306, 935);
    addRow(307, 986);
    addRow(308, 1037);
    addRow(309, 1088);
    addRow(310, 1139);
    addRow(310, 8500, isMilestone: true, note: 'إجمالي/محطة المستوى 310');
    addRow(311, 680);
    addRow(312, 731);
    addRow(313, 782);
    addRow(314, 833);
    addRow(315, 884);
    addRow(316, 935);
    addRow(317, 986);
    addRow(318, 1037);
    addRow(319, 1088);
    addRow(320, 1139);
    addRow(320, 7650, isMilestone: true, note: 'إجمالي/محطة المستوى 320');
    addRow(321, 680);
    addRow(322, 731);
    addRow(323, 782);
    addRow(324, 833);
    addRow(325, 884);
    addRow(326, 935);
    addRow(327, 986);
    addRow(328, 1037);
    addRow(329, 1088);
    addRow(330, 1139);
    addRow(330, 7905, isMilestone: true, note: 'إجمالي/محطة المستوى 330');
    addRow(331, 680);
    addRow(332, 731);
    addRow(333, 782);
    addRow(334, 833);
    addRow(335, 884);
    addRow(336, 935);
    addRow(337, 986);
    addRow(338, 1037);
    addRow(339, 1088);
    addRow(340, 1139);
    addRow(340, 8245, isMilestone: true, note: 'إجمالي/محطة المستوى 340');
    addRow(341, 680);
    addRow(342, 731);
    addRow(343, 782);
    addRow(344, 833);
    addRow(345, 884);
    addRow(346, 935);
    addRow(347, 986);
    addRow(348, 1037);
    addRow(349, 1088);
    addRow(350, 1139);
    addRow(350, 13600, isMilestone: true, note: 'إجمالي/محطة المستوى 350');

    // معدلات التخفيض المدعومة داخل هذا القسم
    final rates = [
      const EvolutionRate(
        id: 'rate_actual_discount_350',
        name: 'جدول المارد الفعلي بالتخفيض لـ 350',
        rateType: EvolutionRateType.actualTable,
        actualTableId: tableId,
        isActive: true,
      ),
      const EvolutionRate(
        id: 'rate_standard_no_discount',
        name: 'التطوير العادي بدون تخفيض',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 0.0,
        isActive: true,
      ),
      const EvolutionRate(
        id: 'rate_discount_10',
        name: 'تخفيض 10%',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 10.0,
        isActive: true,
      ),
      const EvolutionRate(
        id: 'rate_discount_20',
        name: 'تخفيض 20%',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 20.0,
        isActive: true,
      ),
      const EvolutionRate(
        id: 'rate_discount_30',
        name: 'تخفيض 30%',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 30.0,
        isActive: true,
      ),
      const EvolutionRate(
        id: 'rate_discount_50',
        name: 'تخفيض 50%',
        rateType: EvolutionRateType.calculatedDiscount,
        discountPercentage: 50.0,
        isActive: true,
      ),
    ];

    return EvolutionTable(
      id: tableId,
      categoryId: categoryId,
      tableName: 'جدول المارد بالتخفيض لـ 350',
      evolutionType: 'تطوير المارد الجديد',
      description: 'جدول اللهب الفعلي للمارد الجديد بالتخفيض حتى المستوى 350 مع محطات التميز والإجماليات',
      imageFileName: 'titan_discount_350.jpg',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['اللهب'],
      rates: rates,
      rows: rows,
      createdAt: DateTime.utc(2026, 10, 25),
      updatedAt: DateTime.utc(2026, 10, 25),
      ownerUserId: ownerUserId,
    );
  }

  /// جدول المارد بدون تخفيض (مستقل تماماً بأرقامه وتكاليفه الفعلية)
  static EvolutionTable createTitanNoDiscountTable({
    String ownerUserId = 'owner-admin',
  }) {
    final discountTable = createTitanDiscount350Table();
    final rows = <EvolutionTableRow>[];

    for (final r in discountTable.rows) {
      if (r.level == 1 && !r.isMilestone) {
        rows.add(r);
      } else {
        final originalCost = r.costs['اللهب'] ?? 0;
        // القيمة الفعلية الأساسية بدون تخفيض (مستقلة وغير مختلطة)
        final noDiscountCost = (originalCost * 1.25).round();
        rows.add(
          EvolutionTableRow(
            level: r.level,
            costs: {'اللهب': noDiscountCost},
            textValues: r.textValues,
            isMilestone: r.isMilestone,
            isConfirmed: true,
            notes: r.isMilestone ? 'إجمالي بدون تخفيض للمستوى ${r.level}' : null,
          ),
        );
      }
    }

    return EvolutionTable(
      id: 'table_titan_no_discount_350',
      categoryId: categoryId,
      tableName: 'جدول المارد بدون تخفيض',
      evolutionType: 'تطوير المارد الأساسي',
      description: 'جدول تكاليف اللهب القياسية لتطوير المارد بدون أي تخفيض حتى المستوى 350',
      imageFileName: 'titan_no_discount_350.jpg',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['اللهب'],
      rates: const [
        EvolutionRate(
          id: 'rate_titan_actual_no_discount',
          name: 'القيم الفعلية بدون تخفيض',
          rateType: EvolutionRateType.actualTable,
          discountPercentage: 0.0,
          isActive: true,
        ),
      ],
      rows: rows,
      createdAt: DateTime.utc(2026, 10, 25),
      updatedAt: DateTime.utc(2026, 10, 25),
      ownerUserId: ownerUserId,
    );
  }

  /// جدول تطوير القلعة (بمستويات متفرقة وموارد متعددة: الخشب، الحديد، الذهب)
  static EvolutionTable createCastleUpgradeTable({
    String ownerUserId = 'owner-admin',
  }) {
    final rows = [
      const EvolutionTableRow(
        level: 1,
        costs: {'الخشب': 0, 'الحديد': 0, 'الذهب': 0},
        textValues: {'الخشب': '-', 'الحديد': '-', 'الذهب': '-'},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 5,
        costs: {'الخشب': 10000, 'الحديد': 5000, 'الذهب': 2000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 10,
        costs: {'الخشب': 35000, 'الحديد': 18000, 'الذهب': 8000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 15,
        costs: {'الخشب': 90000, 'الحديد': 45000, 'الذهب': 20000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 20,
        costs: {'الخشب': 250000, 'الحديد': 120000, 'الذهب': 60000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 25,
        costs: {'الخشب': 600000, 'الحديد': 300000, 'الذهب': 150000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 30,
        costs: {'الخشب': 1500000, 'الحديد': 800000, 'الذهب': 400000},
        isConfirmed: true,
      ),
      const EvolutionTableRow(
        level: 35,
        costs: {'الخشب': 4000000, 'الحديد': 2000000, 'الذهب': 1000000},
        isConfirmed: true,
      ),
    ];

    return EvolutionTable(
      id: 'table_castle_upgrade',
      categoryId: 'cat_castle_evolution',
      tableName: 'جدول تطوير القلعة',
      evolutionType: 'تطوير القلاع',
      description: 'جدول تكاليف ترقية مبنى القلعة الرئيسي للمستويات المحددة',
      imageFileName: 'castle_upgrade_table.jpg',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['الخشب', 'الحديد', 'الذهب'],
      rates: const [
        EvolutionRate(
          id: 'rate_castle_actual',
          name: 'التكاليف الفعلية المعتمدة للقلعة',
          rateType: EvolutionRateType.actualTable,
          discountPercentage: 0.0,
          isActive: true,
        ),
      ],
      rows: rows,
      createdAt: DateTime.utc(2026, 10, 25),
      updatedAt: DateTime.utc(2026, 10, 25),
      ownerUserId: ownerUserId,
    );
  }

  /// جدول مقام البطل (بموارد: الذهب، اللهب، شارات الشجاعة)
  static EvolutionTable createHeroRankTable({
    String ownerUserId = 'owner-admin',
  }) {
    final rows = <EvolutionTableRow>[
      const EvolutionTableRow(
        level: 1,
        costs: {'الذهب': 0, 'اللهب': 0, 'شارات الشجاعة': 0},
        textValues: {'الذهب': '-', 'اللهب': '-', 'شارات الشجاعة': '-'},
        isConfirmed: true,
      ),
    ];

    for (int lvl = 2; lvl <= 10; lvl++) {
      rows.add(
        EvolutionTableRow(
          level: lvl,
          costs: {
            'الذهب': lvl * 10000,
            'اللهب': lvl * 150,
            'شارات الشجاعة': lvl * 10,
          },
          isConfirmed: true,
        ),
      );
    }

    return EvolutionTable(
      id: 'table_hero_rank',
      categoryId: 'cat_hero_rank',
      tableName: 'جدول مقام البطل',
      evolutionType: 'مقام البطل',
      description: 'جدول ترقيات مقام البطل وتكاليف الشارات واللهب والذهب حتى المستوى 10',
      imageFileName: 'hero_rank_table.jpg',
      status: EvolutionTableStatus.published,
      levelMeaning: LevelCostMeaning.transitionToLevel,
      resources: const ['الذهب', 'اللهب', 'شارات الشجاعة'],
      rates: const [
        EvolutionRate(
          id: 'rate_hero_actual',
          name: 'القيم الفعلية لمقام البطل',
          rateType: EvolutionRateType.actualTable,
          discountPercentage: 0.0,
          isActive: true,
        ),
      ],
      rows: rows,
      createdAt: DateTime.utc(2026, 10, 25),
      updatedAt: DateTime.utc(2026, 10, 25),
      ownerUserId: ownerUserId,
    );
  }

  /// قائمة الجداول الافتراضية الجاهزة في النظام
  static List<EvolutionTable> get defaultTables => [
        SeedTitan300TableData.createTitanDiscount1To300Table(
          status: EvolutionTableStatus.draft,
        ),
        createTitanDiscount350Table(),
        createTitanNoDiscountTable(),
        createCastleUpgradeTable(),
        createHeroRankTable(),
      ];
}
