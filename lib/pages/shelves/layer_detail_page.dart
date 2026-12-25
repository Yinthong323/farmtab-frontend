// import 'dart:math' as math;

// import 'package:fl_chart/fl_chart.dart';
// import 'package:flutter/material.dart';

// import '../../services/layer_service.dart';
// import 'shelf_detail_page.dart' show FarmTabTheme;

// // ─────────────────────────────────────────────────────────────
// // LAYER DETAIL PAGE
// // Tab 1 "Overview": cycle status, canopy figures, trend charts
// // Tab 2 "History":  every day of the cycle from Day 1, newest first
// // ─────────────────────────────────────────────────────────────

// class LayerDetailPage extends StatefulWidget {
//   final Map<String, dynamic> shelf;

//   // One entry from the Growth Monitoring list (layer_id, code, display_name)
//   final Map<String, dynamic> layer;

//   const LayerDetailPage({super.key, required this.shelf, required this.layer});

//   @override
//   State<LayerDetailPage> createState() => _LayerDetailPageState();
// }

// class _LayerDetailPageState extends State<LayerDetailPage>
//     with SingleTickerProviderStateMixin {
//   final LayerService _layerService = LayerService();

//   late final TabController _tabController;

//   Map<String, dynamic>? _detail;
//   bool _isLoading = true;
//   String? _error;

//   // 0 = canopy area, 1 = green pixels, 2 = growth rate
//   int _chartIndex = 0;

//   // Days (in History) currently showing the canopy overlay
//   final Set<int> _overlayDays = {};
//   bool _heroOverlay = false;

//   static const Color _pageBackground = Color(0xFFF6F8F6);

//   @override
//   void initState() {
//     super.initState();
//     _tabController = TabController(length: 2, vsync: this);
//     _load();
//   }

//   @override
//   void dispose() {
//     _tabController.dispose();
//     super.dispose();
//   }

//   Future<void> _load() async {
//     setState(() {
//       _error = null;
//       if (_detail == null) _isLoading = true;
//     });

//     try {
//       final detail = await _layerService.getLayerDetail(
//         siteId: widget.shelf['site_id'],
//         shelfId: widget.shelf['id'],
//         layerId: widget.layer['layer_id'] as int,
//       );

//       if (!mounted) return;

//       setState(() {
//         _detail = detail;
//         _isLoading = false;
//       });
//     } catch (e) {
//       if (!mounted) return;

//       setState(() {
//         _isLoading = false;
//         _error = e.toString().replaceFirst('Exception: ', '');
//       });
//     }
//   }

//   // ------------------------------------------------------------
//   // Data helpers
//   // ------------------------------------------------------------

//   Map<String, dynamic>? get _cycle => _detail?['cycle'] == null
//       ? null
//       : Map<String, dynamic>.from(_detail!['cycle'] as Map);

//   Map<String, dynamic>? get _summary => _detail?['summary'] == null
//       ? null
//       : Map<String, dynamic>.from(_detail!['summary'] as Map);

//   List<Map<String, dynamic>> get _days {
//     final list = (_detail?['days'] as List?) ?? const [];
//     return list.map((d) => Map<String, dynamic>.from(d as Map)).toList();
//   }

//   List<Map<String, dynamic>> get _measuredDays =>
//       _days.where((d) => d['canopy_pixels'] != null).toList();

//   double? _num(dynamic value) {
//     if (value == null) return null;
//     if (value is num) return value.toDouble();
//     return double.tryParse(value.toString());
//   }

//   String _thousands(dynamic value) {
//     final number = _num(value)?.round();
//     if (number == null) return '--';

//     final text = number.abs().toString();
//     final buffer = StringBuffer();

//     for (int i = 0; i < text.length; i++) {
//       if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
//       buffer.write(text[i]);
//     }

//     return number < 0 ? '-$buffer' : buffer.toString();
//   }

//   String _compact(double value) {
//     if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
//     if (value.abs() >= 10) return value.toStringAsFixed(0);
//     return value.toStringAsFixed(1);
//   }

//   static const List<String> _months = [
//     'Jan',
//     'Feb',
//     'Mar',
//     'Apr',
//     'May',
//     'Jun',
//     'Jul',
//     'Aug',
//     'Sep',
//     'Oct',
//     'Nov',
//     'Dec',
//   ];

//   String _date(dynamic value, {bool withYear = true}) {
//     final date = DateTime.tryParse(value?.toString() ?? '');
//     if (date == null) return '--';

//     final base = '${date.day} ${_months[date.month - 1]}';
//     return withYear ? '$base ${date.year}' : base;
//   }

//   String _clock(dynamic value) {
//     final dateTime = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
//     if (dateTime == null) return '';

//     final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
//     final minute = dateTime.minute.toString().padLeft(2, '0');
//     final period = dateTime.hour >= 12 ? 'PM' : 'AM';

//     return '$hour:$minute $period';
//   }

//   // ============================================================
//   // BUILD
//   // ============================================================

//   @override
//   Widget build(BuildContext context) {
//     final name = widget.layer['display_name']?.toString() ?? 'Layer';
//     final code = widget.layer['code']?.toString() ?? '';

//     return Scaffold(
//       backgroundColor: _pageBackground,
//       appBar: _buildAppBar(name, code),
//       body: Column(
//         children: [
//           _buildTabBar(),
//           Expanded(child: _buildBody()),
//         ],
//       ),
//     );
//   }

//   PreferredSizeWidget _buildAppBar(String name, String code) {
//     return AppBar(
//       backgroundColor: Colors.transparent,
//       elevation: 3,
//       shadowColor: FarmTabTheme.fern.withOpacity(0.35),
//       scrolledUnderElevation: 3,
//       centerTitle: false,
//       titleSpacing: 0,
//       shape: const RoundedRectangleBorder(
//         borderRadius: BorderRadius.only(
//           bottomLeft: Radius.circular(22),
//           bottomRight: Radius.circular(22),
//         ),
//       ),
//       leading: IconButton(
//         onPressed: () => Navigator.of(context).maybePop(),
//         icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
//       ),
//       iconTheme: const IconThemeData(color: FarmTabTheme.white),
//       flexibleSpace: ClipRRect(
//         borderRadius: const BorderRadius.only(
//           bottomLeft: Radius.circular(22),
//           bottomRight: Radius.circular(22),
//         ),
//         child: Container(
//           decoration: const BoxDecoration(
//             gradient: LinearGradient(
//               begin: Alignment.topLeft,
//               end: Alignment.bottomRight,
//               colors: [FarmTabTheme.fern, Color(0xFF52B788)],
//             ),
//           ),
//         ),
//       ),
//       title: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Text(
//             name,
//             style: FarmTabTheme.font(
//               size: 17,
//               weight: FontWeight.w700,
//               color: FarmTabTheme.white,
//               letterSpacing: -0.2,
//             ),
//           ),
//           Text(
//             'Camera $code',
//             style: FarmTabTheme.font(
//               size: 12,
//               weight: FontWeight.w500,
//               color: Colors.white.withOpacity(0.85),
//             ),
//           ),
//         ],
//       ),
//       actions: [
//         Material(
//           color: Colors.transparent,
//           child: InkWell(
//             borderRadius: BorderRadius.circular(10),
//             onTap: _load,
//             child: Container(
//               width: 38,
//               height: 38,
//               margin: const EdgeInsets.only(right: 14),
//               alignment: Alignment.center,
//               decoration: BoxDecoration(
//                 color: Colors.white.withOpacity(0.16),
//                 borderRadius: BorderRadius.circular(10),
//                 border: Border.all(color: Colors.white.withOpacity(0.25)),
//               ),
//               child: const Icon(
//                 Icons.refresh_rounded,
//                 size: 19,
//                 color: FarmTabTheme.white,
//               ),
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   Widget _buildTabBar() {
//     return Container(
//       margin: const EdgeInsets.fromLTRB(20, 16, 20, 4),
//       height: 44,
//       padding: const EdgeInsets.all(3),
//       decoration: BoxDecoration(
//         color: const Color(0xFFEBEFEB),
//         borderRadius: BorderRadius.circular(11),
//       ),
//       child: TabBar(
//         controller: _tabController,
//         indicator: BoxDecoration(
//           color: FarmTabTheme.grove,
//           borderRadius: BorderRadius.circular(9),
//         ),
//         indicatorSize: TabBarIndicatorSize.tab,
//         dividerColor: Colors.transparent,
//         labelColor: FarmTabTheme.white,
//         unselectedLabelColor: FarmTabTheme.textM,
//         labelStyle: FarmTabTheme.font(
//           size: 13,
//           weight: FontWeight.w600,
//           color: FarmTabTheme.white,
//         ),
//         unselectedLabelStyle: FarmTabTheme.font(
//           size: 13,
//           weight: FontWeight.w500,
//           color: FarmTabTheme.textM,
//         ),
//         tabs: const [
//           Tab(text: 'Overview'),
//           Tab(text: 'History'),
//         ],
//       ),
//     );
//   }

//   Widget _buildBody() {
//     if (_isLoading) {
//       return const Center(
//         child: CircularProgressIndicator(color: FarmTabTheme.grove),
//       );
//     }

//     if (_error != null && _detail == null) {
//       return _buildErrorState();
//     }

//     return TabBarView(
//       controller: _tabController,
//       children: [_buildOverviewTab(), _buildHistoryTab()],
//     );
//   }

//   // ============================================================
//   // TAB 1 — OVERVIEW
//   // ============================================================

//   Widget _buildOverviewTab() {
//     final cycle = _cycle;

//     return RefreshIndicator(
//       color: FarmTabTheme.grove,
//       onRefresh: _load,
//       child: ListView(
//         physics: const AlwaysScrollableScrollPhysics(),
//         padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
//         children: cycle == null
//             ? [_buildNoCycleState()]
//             : [
//                 _buildCycleCard(cycle),
//                 const SizedBox(height: 16),
//                 _buildLatestPhotoCard(),
//                 const SizedBox(height: 26),
//                 _sectionTitle('Canopy', 'Latest measured values'),
//                 const SizedBox(height: 12),
//                 _buildStatsGrid(),
//                 const SizedBox(height: 26),
//                 _sectionTitle('Trends', 'Day by day since transplant'),
//                 const SizedBox(height: 12),
//                 _buildChartCard(),
//                 const SizedBox(height: 14),
//                 _buildFootnote(),
//               ],
//       ),
//     );
//   }

//   Widget _sectionTitle(String title, String subtitle) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Text(
//           title,
//           style: FarmTabTheme.font(
//             size: 17,
//             weight: FontWeight.w700,
//             color: FarmTabTheme.textH,
//             letterSpacing: -0.2,
//           ),
//         ),
//         const SizedBox(height: 2),
//         Text(
//           subtitle,
//           style: FarmTabTheme.font(
//             size: 12.5,
//             weight: FontWeight.w400,
//             color: FarmTabTheme.textM,
//           ),
//         ),
//       ],
//     );
//   }

//   // ── Cycle status card ──────────────────────────────────────

//   Widget _buildCycleCard(Map<String, dynamic> cycle) {
//     final status = cycle['status']?.toString() ?? '';
//     final isHarvested = status == 'HARVESTED';
//     final day = cycle['current_day'];

//     return Container(
//       padding: const EdgeInsets.all(20),
//       decoration: BoxDecoration(
//         borderRadius: BorderRadius.circular(18),
//         gradient: const LinearGradient(
//           begin: Alignment.topLeft,
//           end: Alignment.bottomRight,
//           colors: [FarmTabTheme.fern, Color.fromARGB(255, 112, 212, 167)],
//         ),
//         boxShadow: [
//           BoxShadow(
//             color: FarmTabTheme.forest.withOpacity(0.25),
//             blurRadius: 16,
//             offset: const Offset(0, 6),
//           ),
//         ],
//       ),
//       child: Row(
//         children: [
//           // Day badge
//           Container(
//             width: 84,
//             height: 84,
//             decoration: BoxDecoration(
//               color: Colors.white.withOpacity(0.12),
//               shape: BoxShape.circle,
//               border: Border.all(
//                 color: Colors.white.withOpacity(0.35),
//                 width: 2,
//               ),
//             ),
//             alignment: Alignment.center,
//             child: Column(
//               mainAxisSize: MainAxisSize.min,
//               children: [
//                 Text(
//                   'DAY',
//                   style: FarmTabTheme.font(
//                     size: 10.5,
//                     weight: FontWeight.w700,
//                     color: FarmTabTheme.mint,
//                     letterSpacing: 1.2,
//                   ),
//                 ),
//                 Text(
//                   '${day ?? '--'}',
//                   style: FarmTabTheme.font(
//                     size: 30,
//                     weight: FontWeight.w800,
//                     color: FarmTabTheme.white,
//                     height: 1.1,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//           const SizedBox(width: 18),
//           Expanded(
//             child: Column(
//               crossAxisAlignment: CrossAxisAlignment.start,
//               children: [
//                 Container(
//                   padding: const EdgeInsets.symmetric(
//                     horizontal: 10,
//                     vertical: 4,
//                   ),
//                   decoration: BoxDecoration(
//                     color: isHarvested
//                         ? FarmTabTheme.amber.withOpacity(0.25)
//                         : FarmTabTheme.mint.withOpacity(0.25),
//                     borderRadius: BorderRadius.circular(20),
//                   ),
//                   child: Text(
//                     isHarvested ? 'Harvested' : 'Growing',
//                     style: FarmTabTheme.font(
//                       size: 11.5,
//                       weight: FontWeight.w700,
//                       color: isHarvested
//                           ? const Color(0xFFFFD8B5)
//                           : FarmTabTheme.mist,
//                     ),
//                   ),
//                 ),
//                 const SizedBox(height: 10),
//                 _cycleLine(
//                   Icons.event_rounded,
//                   'Transplanted ${_date(cycle['transplant_date'])}',
//                 ),
//                 const SizedBox(height: 5),
//                 _cycleLine(
//                   Icons.eco_rounded,
//                   '${cycle['plant_count'] ?? '--'} plants  \u00B7  '
//                   '${cycle['variety'] ?? 'lettuce'}',
//                 ),
//                 if (isHarvested) ...[
//                   const SizedBox(height: 5),
//                   _cycleLine(
//                     Icons.agriculture_rounded,
//                     'Harvested ${_date(cycle['harvest_date'])}'
//                     '${_num(cycle['final_weight_g']) == null ? '' : '  \u00B7  ${_thousands(cycle['final_weight_g'])} g'}',
//                   ),
//                 ],
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _cycleLine(IconData icon, String text) {
//     return Row(
//       children: [
//         Icon(icon, size: 14, color: FarmTabTheme.mint),
//         const SizedBox(width: 7),
//         Expanded(
//           child: Text(
//             text,
//             style: FarmTabTheme.font(
//               size: 12.5,
//               weight: FontWeight.w500,
//               color: FarmTabTheme.white,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // ── Latest photo ───────────────────────────────────────────

//   Widget _buildLatestPhotoCard() {
//     final withPhoto = _days.where((d) => d['image'] != null).toList();

//     if (withPhoto.isEmpty) {
//       return Container(
//         padding: const EdgeInsets.all(22),
//         decoration: FarmTabTheme.cardDecoration,
//         child: Row(
//           children: [
//             Container(
//               width: 44,
//               height: 44,
//               decoration: BoxDecoration(
//                 color: FarmTabTheme.mist,
//                 borderRadius: BorderRadius.circular(12),
//               ),
//               child: const Icon(
//                 Icons.hourglass_empty_rounded,
//                 color: FarmTabTheme.fern,
//                 size: 22,
//               ),
//             ),
//             const SizedBox(width: 14),
//             Expanded(
//               child: Text(
//                 'No photo in this cycle yet. Cameras take a photo every day at 8:00 PM.',
//                 style: FarmTabTheme.font(
//                   size: 13,
//                   weight: FontWeight.w400,
//                   color: FarmTabTheme.textB,
//                   height: 1.4,
//                 ),
//               ),
//             ),
//           ],
//         ),
//       );
//     }

//     final latest = withPhoto.last;
//     final image = Map<String, dynamic>.from(latest['image'] as Map);

//     final overlay = image['overlay_url']?.toString();
//     final hasOverlay = overlay != null && overlay.isNotEmpty;
//     final String path = (_heroOverlay && overlay != null && overlay.isNotEmpty)
//         ? overlay
//         : image['image_url'].toString();

//     return Container(
//       clipBehavior: Clip.antiAlias,
//       decoration: FarmTabTheme.cardDecoration,
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           AspectRatio(
//             aspectRatio: 4 / 3,
//             child: Stack(
//               fit: StackFit.expand,
//               children: [
//                 GestureDetector(
//                   onTap: () => _openFullImage(
//                     'Day ${latest['day']}',
//                     path,
//                     image['captured_at'],
//                   ),
//                   child: _networkImage(path),
//                 ),
//                 Positioned(
//                   left: 12,
//                   top: 12,
//                   child: _darkChip('Day ${latest['day']}  \u00B7  Latest'),
//                 ),
//                 if (hasOverlay)
//                   Positioned(
//                     right: 12,
//                     top: 12,
//                     child: _overlaySwitch(
//                       showOverlay: _heroOverlay,
//                       onTap: () => setState(() => _heroOverlay = !_heroOverlay),
//                     ),
//                   ),
//               ],
//             ),
//           ),
//           Padding(
//             padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
//             child: Row(
//               children: [
//                 const Icon(
//                   Icons.schedule_rounded,
//                   size: 14,
//                   color: FarmTabTheme.textM,
//                 ),
//                 const SizedBox(width: 6),
//                 Text(
//                   '${_date(latest['date'], withYear: false)}, ${_clock(image['captured_at'])}',
//                   style: FarmTabTheme.font(
//                     size: 12.5,
//                     weight: FontWeight.w500,
//                     color: FarmTabTheme.textB,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ── Stats grid ─────────────────────────────────────────────

//   Widget _buildStatsGrid() {
//     final summary = _summary ?? const {};

//     final latestCm2 = _num(summary['latest_cm2']);
//     final growth = _num(summary['growth_cm2_per_day']);
//     final growthAvg = _num(summary['growth_3day_avg_cm2']);
//     final growthPct = _num(summary['growth_pct']);
//     final latestDay = summary['latest_day'];

//     String growthText = '--';
//     if (growth != null) {
//       growthText = '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}';
//     }

//     String growthSub = 'Needs two days with photos';
//     if (growth != null) {
//       final pct = growthPct == null
//           ? ''
//           : '${growthPct >= 0 ? '+' : ''}${growthPct.toStringAsFixed(1)}%';
//       growthSub = growthAvg == null
//           ? pct
//           : '3-day avg ${growthAvg >= 0 ? '+' : ''}${growthAvg.toStringAsFixed(1)}  \u00B7  $pct';
//     }

//     return Column(
//       children: [
//         Row(
//           children: [
//             Expanded(
//               child: _statTile(
//                 icon: Icons.crop_free_rounded,
//                 label: 'Canopy area',
//                 value: latestCm2 == null ? '--' : latestCm2.toStringAsFixed(1),
//                 unit: 'cm\u00B2',
//                 sub: latestDay == null
//                     ? 'No measurement yet'
//                     : 'Day $latestDay  \u00B7  approx.',
//               ),
//             ),
//             const SizedBox(width: 12),
//             Expanded(
//               child: _statTile(
//                 icon: Icons.grain_rounded,
//                 label: 'Green pixels',
//                 value: _thousands(summary['latest_pixels']),
//                 unit: '',
//                 sub: latestDay == null
//                     ? 'No measurement yet'
//                     : 'Day $latestDay',
//               ),
//             ),
//           ],
//         ),
//         const SizedBox(height: 12),
//         Row(
//           children: [
//             Expanded(
//               child: _statTile(
//                 icon: growth != null && growth < 0
//                     ? Icons.trending_down_rounded
//                     : Icons.trending_up_rounded,
//                 label: 'Growth rate',
//                 value: growthText,
//                 unit: 'cm\u00B2/day',
//                 sub: growthSub,
//                 accent: growth != null && growth < 0
//                     ? FarmTabTheme.alertRed
//                     : null,
//               ),
//             ),
//             const SizedBox(width: 12),
//             Expanded(
//               child: _statTile(
//                 icon: Icons.photo_library_outlined,
//                 label: 'Days with photos',
//                 value: '${summary['photo_days'] ?? 0}',
//                 unit: '/ ${summary['total_days'] ?? 0}',
//                 sub: 'Days recorded in this cycle',
//               ),
//             ),
//           ],
//         ),
//       ],
//     );
//   }

//   Widget _statTile({
//     required IconData icon,
//     required String label,
//     required String value,
//     required String unit,
//     required String sub,
//     Color? accent,
//   }) {
//     final color = accent ?? FarmTabTheme.grove;

//     return Container(
//       padding: const EdgeInsets.all(16),
//       decoration: FarmTabTheme.cardDecoration,
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Row(
//             children: [
//               Container(
//                 width: 34,
//                 height: 34,
//                 decoration: BoxDecoration(
//                   color: color.withOpacity(0.10),
//                   borderRadius: BorderRadius.circular(10),
//                 ),
//                 alignment: Alignment.center,
//                 child: Icon(icon, size: 17, color: color),
//               ),
//               const SizedBox(width: 10),
//               Expanded(
//                 child: Text(
//                   label,
//                   style: FarmTabTheme.font(
//                     size: 12.5,
//                     weight: FontWeight.w600,
//                     color: FarmTabTheme.textM,
//                   ),
//                 ),
//               ),
//             ],
//           ),
//           const SizedBox(height: 14),
//           RichText(
//             text: TextSpan(
//               children: [
//                 TextSpan(
//                   text: value,
//                   style: FarmTabTheme.font(
//                     size: 22,
//                     weight: FontWeight.w800,
//                     color: accent ?? FarmTabTheme.textH,
//                     letterSpacing: -0.4,
//                   ),
//                 ),
//                 if (unit.isNotEmpty)
//                   TextSpan(
//                     text: ' $unit',
//                     style: FarmTabTheme.font(
//                       size: 12,
//                       weight: FontWeight.w500,
//                       color: FarmTabTheme.textM,
//                     ),
//                   ),
//               ],
//             ),
//           ),
//           const SizedBox(height: 4),
//           Text(
//             sub,
//             maxLines: 2,
//             overflow: TextOverflow.ellipsis,
//             style: FarmTabTheme.font(
//               size: 11.5,
//               weight: FontWeight.w400,
//               color: FarmTabTheme.textM,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   // ── Charts ─────────────────────────────────────────────────

//   Widget _buildChartCard() {
//     const labels = ['Canopy Area', 'Green Pixels', 'Growth Rate'];

//     return Container(
//       padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
//       decoration: FarmTabTheme.cardDecoration,
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           // Chart selector
//           Container(
//             height: 40,
//             padding: const EdgeInsets.all(3),
//             decoration: BoxDecoration(
//               color: const Color(0xFFF2F2F2),
//               borderRadius: BorderRadius.circular(10),
//             ),
//             child: Row(
//               children: List.generate(labels.length, (index) {
//                 final selected = _chartIndex == index;

//                 return Expanded(
//                   child: GestureDetector(
//                     onTap: () => setState(() => _chartIndex = index),
//                     child: AnimatedContainer(
//                       duration: const Duration(milliseconds: 150),
//                       margin: const EdgeInsets.symmetric(horizontal: 2),
//                       decoration: BoxDecoration(
//                         color: selected
//                             ? FarmTabTheme.grove
//                             : Colors.transparent,
//                         borderRadius: BorderRadius.circular(8),
//                       ),
//                       alignment: Alignment.center,
//                       child: Text(
//                         labels[index],
//                         style: FarmTabTheme.font(
//                           size: 12,
//                           weight: FontWeight.w600,
//                           color: selected
//                               ? FarmTabTheme.white
//                               : FarmTabTheme.textM,
//                         ),
//                       ),
//                     ),
//                   ),
//                 );
//               }),
//             ),
//           ),
//           const SizedBox(height: 18),
//           Text(
//             switch (_chartIndex) {
//               0 => 'Canopy area (cm\u00B2, approx.)',
//               1 => 'Green pixels',
//               _ => 'Growth rate (cm\u00B2 per day)',
//             },
//             style: FarmTabTheme.font(
//               size: 13.5,
//               weight: FontWeight.w700,
//               color: FarmTabTheme.textH,
//             ),
//           ),
//           const SizedBox(height: 14),
//           SizedBox(
//             height: 230,
//             child: _chartIndex == 2 ? _buildGrowthChart() : _buildCanopyChart(),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _chartEmpty(String text) {
//     return Center(
//       child: Column(
//         mainAxisSize: MainAxisSize.min,
//         children: [
//           const Icon(
//             Icons.show_chart_rounded,
//             size: 34,
//             color: Color(0xFFC8D3CB),
//           ),
//           const SizedBox(height: 8),
//           Text(
//             text,
//             textAlign: TextAlign.center,
//             style: FarmTabTheme.font(
//               size: 12.5,
//               weight: FontWeight.w400,
//               color: FarmTabTheme.textM,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   double _dayInterval(double minX, double maxX) {
//     final range = maxX - minX;
//     return math.max(1, (range / 6).ceil()).toDouble();
//   }

//   Widget _dayLabel(double value, TitleMeta meta) {
//     if (value != value.roundToDouble()) return const SizedBox.shrink();

//     return SideTitleWidget(
//       meta: meta,
//       child: Text(
//         'D${value.toInt()}',
//         style: FarmTabTheme.font(
//           size: 10.5,
//           weight: FontWeight.w500,
//           color: FarmTabTheme.textM,
//         ),
//       ),
//     );
//   }

//   Widget _valueLabel(double value, TitleMeta meta) {
//     return Padding(
//       padding: const EdgeInsets.only(right: 6),
//       child: Text(
//         _compact(value),
//         textAlign: TextAlign.right,
//         style: FarmTabTheme.font(
//           size: 10.5,
//           weight: FontWeight.w400,
//           color: FarmTabTheme.textM,
//         ),
//       ),
//     );
//   }

//   Widget _buildCanopyChart() {
//     final key = _chartIndex == 0 ? 'canopy_cm2' : 'canopy_pixels';
//     final unit = _chartIndex == 0 ? ' cm\u00B2' : ' px';

//     final spots = <FlSpot>[];

//     for (final day in _measuredDays) {
//       final x = _num(day['day']);
//       final y = _num(day[key]);
//       if (x != null && y != null) spots.add(FlSpot(x, y));
//     }

//     if (spots.isEmpty) {
//       return _chartEmpty(
//         'Canopy data appears after the first photo of this cycle.',
//       );
//     }

//     final minX = math.max(0.0, spots.first.x - 1);
//     final maxX = spots.last.x + 1;
//     final maxValue = spots.map((s) => s.y).reduce(math.max);
//     final maxY = maxValue <= 0 ? 1.0 : maxValue * 1.18;
//     final interval = _dayInterval(minX, maxX);

//     return LineChart(
//       LineChartData(
//         minX: minX,
//         maxX: maxX,
//         minY: 0,
//         maxY: maxY,
//         gridData: FlGridData(
//           show: true,
//           drawVerticalLine: false,
//           horizontalInterval: maxY / 4,
//           getDrawingHorizontalLine: (value) =>
//               FlLine(color: FarmTabTheme.border, strokeWidth: 1),
//         ),
//         borderData: FlBorderData(
//           show: true,
//           border: const Border(bottom: BorderSide(color: FarmTabTheme.border)),
//         ),
//         titlesData: FlTitlesData(
//           topTitles: const AxisTitles(
//             sideTitles: SideTitles(showTitles: false),
//           ),
//           rightTitles: const AxisTitles(
//             sideTitles: SideTitles(showTitles: false),
//           ),
//           leftTitles: AxisTitles(
//             sideTitles: SideTitles(
//               showTitles: true,
//               reservedSize: 44,
//               interval: maxY / 4,
//               getTitlesWidget: _valueLabel,
//             ),
//           ),
//           bottomTitles: AxisTitles(
//             sideTitles: SideTitles(
//               showTitles: true,
//               reservedSize: 28,
//               interval: interval,
//               getTitlesWidget: _dayLabel,
//             ),
//           ),
//         ),
//         lineTouchData: LineTouchData(
//           enabled: true,
//           touchTooltipData: LineTouchTooltipData(
//             fitInsideVertically: true,
//             fitInsideHorizontally: true,
//             getTooltipItems: (touchedSpots) {
//               return touchedSpots.map((spot) {
//                 final value = _chartIndex == 0
//                     ? spot.y.toStringAsFixed(1)
//                     : _thousands(spot.y);

//                 return LineTooltipItem(
//                   'Day ${spot.x.toInt()}\n$value$unit',
//                   FarmTabTheme.font(
//                     size: 12,
//                     weight: FontWeight.w600,
//                     color: FarmTabTheme.white,
//                   ),
//                 );
//               }).toList();
//             },
//           ),
//         ),
//         lineBarsData: [
//           LineChartBarData(
//             spots: spots,
//             isCurved: true,
//             curveSmoothness: 0.25,
//             preventCurveOverShooting: true,
//             color: FarmTabTheme.grove,
//             barWidth: 3,
//             dotData: FlDotData(
//               show: true,
//               getDotPainter: (spot, percent, bar, index) {
//                 return FlDotCirclePainter(
//                   radius: 3.5,
//                   color: FarmTabTheme.grove,
//                   strokeWidth: 2,
//                   strokeColor: FarmTabTheme.white,
//                 );
//               },
//             ),
//             belowBarData: BarAreaData(
//               show: true,
//               gradient: LinearGradient(
//                 begin: Alignment.topCenter,
//                 end: Alignment.bottomCenter,
//                 colors: [
//                   FarmTabTheme.mint.withOpacity(0.45),
//                   FarmTabTheme.mint.withOpacity(0.0),
//                 ],
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildGrowthChart() {
//     final bars = <BarChartGroupData>[];
//     final values = <double>[];

//     for (final day in _days) {
//       final x = _num(day['day']);
//       final y = _num(day['growth_cm2_per_day']);
//       if (x == null || y == null) continue;

//       values.add(y);
//       bars.add(
//         BarChartGroupData(
//           x: x.toInt(),
//           barRods: [
//             BarChartRodData(
//               toY: y,
//               width: 14,
//               color: y >= 0 ? FarmTabTheme.fern : FarmTabTheme.alertRed,
//               borderRadius: BorderRadius.circular(4),
//             ),
//           ],
//         ),
//       );
//     }

//     if (bars.isEmpty) {
//       return _chartEmpty('Growth rate appears once two days have photos.');
//     }

//     final maxValue = values.reduce(math.max);
//     final minValue = values.reduce(math.min);

//     double maxY = math.max(0.0, maxValue) * 1.25;
//     double minY = math.min(0.0, minValue) * 1.25;
//     if (maxY == 0 && minY == 0) maxY = 1;

//     final step = (maxY - minY) / 4;

//     return BarChart(
//       BarChartData(
//         alignment: BarChartAlignment.spaceAround,
//         minY: minY,
//         maxY: maxY,
//         gridData: FlGridData(
//           show: true,
//           drawVerticalLine: false,
//           horizontalInterval: step,
//           getDrawingHorizontalLine: (value) => FlLine(
//             color: value == 0 ? const Color(0xFFBDBDBD) : FarmTabTheme.border,
//             strokeWidth: 1,
//           ),
//         ),
//         borderData: FlBorderData(show: false),
//         titlesData: FlTitlesData(
//           topTitles: const AxisTitles(
//             sideTitles: SideTitles(showTitles: false),
//           ),
//           rightTitles: const AxisTitles(
//             sideTitles: SideTitles(showTitles: false),
//           ),
//           leftTitles: AxisTitles(
//             sideTitles: SideTitles(
//               showTitles: true,
//               reservedSize: 44,
//               interval: step,
//               getTitlesWidget: _valueLabel,
//             ),
//           ),
//           bottomTitles: AxisTitles(
//             sideTitles: SideTitles(
//               showTitles: true,
//               reservedSize: 28,
//               getTitlesWidget: _dayLabel,
//             ),
//           ),
//         ),
//         barTouchData: BarTouchData(
//           enabled: true,
//           touchTooltipData: BarTouchTooltipData(
//             fitInsideVertically: true,
//             fitInsideHorizontally: true,
//             getTooltipItem: (group, groupIndex, rod, rodIndex) {
//               final value = rod.toY;
//               return BarTooltipItem(
//                 'Day ${group.x}\n${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)} cm\u00B2/day',
//                 FarmTabTheme.font(
//                   size: 12,
//                   weight: FontWeight.w600,
//                   color: FarmTabTheme.white,
//                 ),
//               );
//             },
//           ),
//         ),
//         barGroups: bars,
//       ),
//     );
//   }

//   Widget _buildFootnote() {
//     return Row(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         const Icon(
//           Icons.info_outline_rounded,
//           size: 14,
//           color: FarmTabTheme.textM,
//         ),
//         const SizedBox(width: 6),
//         Expanded(
//           child: Text(
//             'Canopy area is an estimate from a fixed side-angle camera. '
//             'Compare a layer with itself over time, not with other layers.',
//             style: FarmTabTheme.font(
//               size: 11.5,
//               weight: FontWeight.w400,
//               color: FarmTabTheme.textM,
//               height: 1.4,
//             ),
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // TAB 2 — HISTORY
//   // ============================================================

//   Widget _buildHistoryTab() {
//     if (_cycle == null) {
//       return ListView(
//         padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
//         children: [_buildNoCycleState()],
//       );
//     }

//     final days = _days.reversed.toList();

//     return RefreshIndicator(
//       color: FarmTabTheme.grove,
//       onRefresh: _load,
//       child: days.isEmpty
//           ? ListView(
//               physics: const AlwaysScrollableScrollPhysics(),
//               padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
//               children: [
//                 SizedBox(
//                   height: 260,
//                   child: _chartEmpty('No days recorded in this cycle yet.'),
//                 ),
//               ],
//             )
//           : ListView.separated(
//               physics: const AlwaysScrollableScrollPhysics(),
//               padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
//               itemCount: days.length,
//               separatorBuilder: (context, index) => const SizedBox(height: 14),
//               itemBuilder: (context, index) => _buildHistoryEntry(days[index]),
//             ),
//     );
//   }

//   Widget _dayBadge(dynamic day, {bool highlight = false}) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
//       decoration: BoxDecoration(
//         color: highlight ? FarmTabTheme.grove : FarmTabTheme.mist,
//         borderRadius: BorderRadius.circular(8),
//       ),
//       child: Text(
//         'Day $day',
//         style: FarmTabTheme.font(
//           size: 12,
//           weight: FontWeight.w700,
//           color: highlight ? FarmTabTheme.white : FarmTabTheme.grove,
//         ),
//       ),
//     );
//   }

//   Widget _buildHistoryEntry(Map<String, dynamic> entry) {
//     final dayNumber = entry['day'] as int;
//     final isHarvestDay = entry['is_harvest_day'] == true;

//     final image = entry['image'] == null
//         ? null
//         : Map<String, dynamic>.from(entry['image'] as Map);

//     // A day without a photo: one compact row
//     if (image == null) {
//       return Container(
//         padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
//         decoration: BoxDecoration(
//           color: FarmTabTheme.white,
//           borderRadius: BorderRadius.circular(14),
//           border: Border.all(color: FarmTabTheme.border),
//         ),
//         child: Row(
//           children: [
//             _dayBadge(dayNumber),
//             const SizedBox(width: 12),
//             Text(
//               _date(entry['date']),
//               style: FarmTabTheme.font(
//                 size: 13,
//                 weight: FontWeight.w600,
//                 color: FarmTabTheme.textB,
//               ),
//             ),
//             const Spacer(),
//             const Icon(
//               Icons.no_photography_outlined,
//               size: 16,
//               color: FarmTabTheme.textM,
//             ),
//             const SizedBox(width: 6),
//             Text(
//               'No photo',
//               style: FarmTabTheme.font(
//                 size: 12.5,
//                 weight: FontWeight.w500,
//                 color: FarmTabTheme.textM,
//               ),
//             ),
//           ],
//         ),
//       );
//     }

//     final overlay = image['overlay_url']?.toString();
//     final hasOverlay = overlay != null && overlay.isNotEmpty;
//     final showOverlay = hasOverlay && _overlayDays.contains(dayNumber);
//     final String path = (showOverlay && overlay != null)
//         ? overlay
//         : image['image_url'].toString();

//     final cm2 = _num(entry['canopy_cm2']);
//     final growth = _num(entry['growth_cm2_per_day']);

//     return Container(
//       clipBehavior: Clip.antiAlias,
//       decoration: FarmTabTheme.cardDecoration,
//       child: Column(
//         crossAxisAlignment: CrossAxisAlignment.start,
//         children: [
//           Padding(
//             padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
//             child: Row(
//               children: [
//                 _dayBadge(dayNumber, highlight: isHarvestDay),
//                 const SizedBox(width: 12),
//                 Expanded(
//                   child: Text(
//                     '${_date(entry['date'])}  \u00B7  ${_clock(image['captured_at'])}',
//                     style: FarmTabTheme.font(
//                       size: 13,
//                       weight: FontWeight.w600,
//                       color: FarmTabTheme.textB,
//                     ),
//                   ),
//                 ),
//                 if (isHarvestDay)
//                   Text(
//                     'Harvest',
//                     style: FarmTabTheme.font(
//                       size: 12,
//                       weight: FontWeight.w700,
//                       color: FarmTabTheme.grove,
//                     ),
//                   ),
//               ],
//             ),
//           ),
//           AspectRatio(
//             aspectRatio: 4 / 3,
//             child: Stack(
//               fit: StackFit.expand,
//               children: [
//                 GestureDetector(
//                   onTap: () => _openFullImage(
//                     'Day $dayNumber',
//                     path,
//                     image['captured_at'],
//                   ),
//                   child: _networkImage(path),
//                 ),
//                 if (hasOverlay)
//                   Positioned(
//                     right: 12,
//                     top: 12,
//                     child: _overlaySwitch(
//                       showOverlay: showOverlay,
//                       onTap: () {
//                         setState(() {
//                           if (showOverlay) {
//                             _overlayDays.remove(dayNumber);
//                           } else {
//                             _overlayDays.add(dayNumber);
//                           }
//                         });
//                       },
//                     ),
//                   ),
//               ],
//             ),
//           ),
//           Padding(
//             padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
//             child: Row(
//               children: [
//                 Expanded(
//                   child: _miniStat(
//                     'Canopy area',
//                     cm2 == null ? '--' : '${cm2.toStringAsFixed(1)} cm\u00B2',
//                   ),
//                 ),
//                 Expanded(
//                   child: _miniStat(
//                     'Green pixels',
//                     _thousands(entry['canopy_pixels']),
//                   ),
//                 ),
//                 Expanded(
//                   child: _miniStat(
//                     'Growth',
//                     growth == null
//                         ? '--'
//                         : '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}/day',
//                     color: growth != null && growth < 0
//                         ? FarmTabTheme.alertRed
//                         : null,
//                   ),
//                 ),
//               ],
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _miniStat(String label, String value, {Color? color}) {
//     return Column(
//       crossAxisAlignment: CrossAxisAlignment.start,
//       children: [
//         Text(
//           label,
//           style: FarmTabTheme.font(
//             size: 11,
//             weight: FontWeight.w500,
//             color: FarmTabTheme.textM,
//           ),
//         ),
//         const SizedBox(height: 3),
//         Text(
//           value,
//           style: FarmTabTheme.font(
//             size: 14,
//             weight: FontWeight.w700,
//             color: color ?? FarmTabTheme.textH,
//           ),
//         ),
//       ],
//     );
//   }

//   // ============================================================
//   // SHARED PIECES
//   // ============================================================

//   Widget _networkImage(String path) {
//     final url = LayerService.imageUrl(path);

//     return Image.network(
//       url,
//       key: ValueKey(url),
//       fit: BoxFit.cover,
//       width: double.infinity,
//       loadingBuilder: (context, child, progress) {
//         if (progress == null) return child;

//         return Container(
//           color: const Color(0xFFF2F4F2),
//           alignment: Alignment.center,
//           child: const SizedBox(
//             width: 22,
//             height: 22,
//             child: CircularProgressIndicator(
//               strokeWidth: 2.5,
//               color: FarmTabTheme.grove,
//             ),
//           ),
//         );
//       },
//       errorBuilder: (context, error, stackTrace) {
//         return Container(
//           color: const Color(0xFFF2F4F2),
//           alignment: Alignment.center,
//           child: const Icon(
//             Icons.broken_image_outlined,
//             size: 30,
//             color: Color(0xFFB0B0B0),
//           ),
//         );
//       },
//     );
//   }

//   Widget _darkChip(String text) {
//     return Container(
//       padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
//       decoration: BoxDecoration(
//         color: Colors.black.withOpacity(0.55),
//         borderRadius: BorderRadius.circular(20),
//       ),
//       child: Text(
//         text,
//         style: FarmTabTheme.font(
//           size: 11.5,
//           weight: FontWeight.w700,
//           color: Colors.white,
//         ),
//       ),
//     );
//   }

//   Widget _overlaySwitch({
//     required bool showOverlay,
//     required VoidCallback onTap,
//   }) {
//     return Material(
//       color: Colors.black.withOpacity(0.55),
//       borderRadius: BorderRadius.circular(20),
//       child: InkWell(
//         borderRadius: BorderRadius.circular(20),
//         onTap: onTap,
//         child: Padding(
//           padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
//           child: Row(
//             mainAxisSize: MainAxisSize.min,
//             children: [
//               Icon(
//                 showOverlay ? Icons.photo_outlined : Icons.layers_rounded,
//                 size: 14,
//                 color: Colors.white,
//               ),
//               const SizedBox(width: 6),
//               Text(
//                 showOverlay ? 'Photo' : 'Canopy',
//                 style: FarmTabTheme.font(
//                   size: 11.5,
//                   weight: FontWeight.w600,
//                   color: Colors.white,
//                 ),
//               ),
//             ],
//           ),
//         ),
//       ),
//     );
//   }

//   void _openFullImage(String title, String path, dynamic capturedAt) {
//     final url = LayerService.imageUrl(path);
//     final when = _clock(capturedAt);

//     Navigator.push(
//       context,
//       MaterialPageRoute(
//         builder: (context) => Scaffold(
//           backgroundColor: Colors.black,
//           appBar: AppBar(
//             backgroundColor: Colors.black,
//             foregroundColor: Colors.white,
//             title: Text(
//               when.isEmpty ? title : '$title  \u00B7  $when',
//               style: FarmTabTheme.font(
//                 size: 14.5,
//                 weight: FontWeight.w600,
//                 color: Colors.white,
//               ),
//             ),
//           ),
//           body: Center(
//             child: InteractiveViewer(
//               minScale: 1,
//               maxScale: 5,
//               child: Image.network(url, fit: BoxFit.contain),
//             ),
//           ),
//         ),
//       ),
//     );
//   }

//   Widget _buildNoCycleState() {
//     return Container(
//       padding: const EdgeInsets.all(28),
//       decoration: FarmTabTheme.cardDecoration,
//       child: Column(
//         children: [
//           Container(
//             width: 64,
//             height: 64,
//             decoration: BoxDecoration(
//               color: FarmTabTheme.mist,
//               borderRadius: BorderRadius.circular(18),
//             ),
//             child: const Icon(
//               Icons.eco_rounded,
//               size: 30,
//               color: FarmTabTheme.fern,
//             ),
//           ),
//           const SizedBox(height: 14),
//           Text(
//             'No growing cycle yet',
//             style: FarmTabTheme.font(
//               size: 16,
//               weight: FontWeight.w700,
//               color: FarmTabTheme.textH,
//             ),
//           ),
//           const SizedBox(height: 6),
//           Text(
//             'Start a cycle for this layer on the Growth Monitoring page. '
//             'Its daily photos and canopy trends will appear here.',
//             textAlign: TextAlign.center,
//             style: FarmTabTheme.font(
//               size: 13,
//               weight: FontWeight.w400,
//               color: FarmTabTheme.textM,
//               height: 1.4,
//             ),
//           ),
//         ],
//       ),
//     );
//   }

//   Widget _buildErrorState() {
//     return Center(
//       child: Padding(
//         padding: const EdgeInsets.all(24),
//         child: Column(
//           mainAxisSize: MainAxisSize.min,
//           children: [
//             const Icon(
//               Icons.error_outline_rounded,
//               size: 34,
//               color: FarmTabTheme.alertRed,
//             ),
//             const SizedBox(height: 10),
//             Text(
//               _error ?? 'Unable to load layer details.',
//               textAlign: TextAlign.center,
//               style: FarmTabTheme.font(
//                 size: 13.5,
//                 weight: FontWeight.w400,
//                 color: FarmTabTheme.textB,
//               ),
//             ),
//             const SizedBox(height: 14),
//             OutlinedButton(
//               onPressed: _load,
//               style: FarmTabTheme.outlinedButton,
//               child: Text(
//                 'Retry',
//                 style: FarmTabTheme.font(
//                   size: 13,
//                   weight: FontWeight.w600,
//                   color: FarmTabTheme.grove,
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../config.dart';
import '../../services/layer_service.dart';
import 'growth_style.dart';
import 'mask_editor_page.dart';
import 'photo_quality.dart';
import 'quick_view_page.dart';

// ─────────────────────────────────────────────────────────────
// LAYER DETAIL PAGE
// Tab 1 "Overview": cycle status, latest photo, canopy figures, trends
// Tab 2 "History":  every day of the cycle, with a date filter and Quick View
// ─────────────────────────────────────────────────────────────

class LayerDetailPage extends StatefulWidget {
  final Map<String, dynamic> shelf;

  // One entry from the Growth Monitoring list (layer_id, code, display_name)
  final Map<String, dynamic> layer;

  // A specific cycle to show (Growth History). Null = the active cycle,
  // or the latest harvested one.
  final int? cycleId;

  // Past cycle opened from Growth History: view only, nothing can be changed.
  final bool readOnly;

  // An admin: may open the "Modify Green Mask" developer tool (only in a
  // build made with --dart-define=ENABLE_MASK_EDITOR=true). Also for a
  // read-only past cycle, because harvest values come from its photos.
  final bool canEditMasks;

  const LayerDetailPage({
    super.key,
    required this.shelf,
    required this.layer,
    this.cycleId,
    this.readOnly = false,
    this.canEditMasks = false,
  });

  @override
  State<LayerDetailPage> createState() => _LayerDetailPageState();
}

class _LayerDetailPageState extends State<LayerDetailPage>
    with SingleTickerProviderStateMixin {
  final LayerService _layerService = LayerService();

  late final TabController _tabController;

  Map<String, dynamic>? _detail;
  bool _isLoading = true;
  String? _error;

  // Photo / canopy overlay switches
  final Set<int> _overlayDays = {};
  bool _heroOverlay = false;

  // History filter
  DateTime? _filterFrom;
  DateTime? _filterTo;
  bool _photosOnly = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      if (_detail == null) _isLoading = true;
    });

    try {
      final detail = await _layerService.getLayerDetail(
        siteId: widget.shelf['site_id'],
        shelfId: widget.shelf['id'],
        layerId: widget.layer['layer_id'] as int,
        cycleId: widget.cycleId,
      );

      if (!mounted) return;

      setState(() {
        _detail = detail;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  bool get _canEditMasks => kEnableMaskEditor && widget.canEditMasks;

  // Open the mask editor on this day's photo; Previous / Next move
  // through the other editable photos of the cycle.
  Future<void> _openMaskEditor(int imageId) async {
    final photos = <MaskEditorPhoto>[];

    for (final day in _days) {
      if (day['editable'] != true || day['image'] == null) continue;

      photos.add(
        MaskEditorPhoto(
          layerId: widget.layer['layer_id'] as int,
          imageId: (day['image'] as Map)['id'] as int,
          layerCode: (widget.layer['code'] ?? '').toString(),
          day: day['day'] as int?,
        ),
      );
    }

    final index = photos.indexWhere((p) => p.imageId == imageId);
    if (index < 0) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MaskEditorPage(
          siteId: widget.shelf['site_id'] as int,
          shelfId: widget.shelf['id'] as int,
          photos: photos,
          startIndex: index,
        ),
      ),
    );

    // A saved or reverted edit changes this cycle's figures
    if (mounted) _load();
  }

  // ------------------------------------------------------------
  // Data helpers
  // ------------------------------------------------------------

  Map<String, dynamic>? get _cycle => _detail?['cycle'] == null
      ? null
      : Map<String, dynamic>.from(_detail!['cycle'] as Map);

  Map<String, dynamic>? get _summary => _detail?['summary'] == null
      ? null
      : Map<String, dynamic>.from(_detail!['summary'] as Map);

  List<Map<String, dynamic>> get _days {
    final list = (_detail?['days'] as List?) ?? const [];
    return list.map((d) => Map<String, dynamic>.from(d as Map)).toList();
  }

  // Days up to the ready date. Photos taken after it (a late harvest)
  // only appear in History and Quick View, marked "After harvest".
  List<Map<String, dynamic>> get _cycleDays =>
      _days.where((d) => d['after_ready_date'] != true).toList();

  String get _status => _cycle?['status']?.toString() ?? '';

  // The last day the History presets and date picker can reach:
  // today for a running cycle, the last recorded day for a finished one.
  DateTime get _rangeEnd {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_status == 'ACTIVE' || _days.isEmpty) return today;

    final last = DateTime.tryParse(_days.last['date']?.toString() ?? '');
    if (last == null) return today;

    return DateTime(last.year, last.month, last.day);
  }

  // Days that pass the History filter
  List<Map<String, dynamic>> get _filteredDays {
    return _days.where((d) {
      final date = DateTime.tryParse(d['date']?.toString() ?? '');

      if (date == null) return true;

      final day = DateTime(date.year, date.month, date.day);

      if (_filterFrom != null && day.isBefore(_filterFrom!)) return false;
      if (_filterTo != null && day.isAfter(_filterTo!)) return false;
      if (_photosOnly && d['image'] == null) return false;

      return true;
    }).toList();
  }

  bool get _filterActive =>
      _filterFrom != null || _filterTo != null || _photosOnly;

  double? _num(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  String _thousands(dynamic value) {
    final number = _num(value)?.round();
    if (number == null) return '--';

    final text = number.abs().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) buffer.write(',');
      buffer.write(text[i]);
    }

    return number < 0 ? '-$buffer' : buffer.toString();
  }

  String _compact(double value) {
    if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
    if (value.abs() >= 10) return value.toStringAsFixed(0);
    return value.toStringAsFixed(1);
  }

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _date(dynamic value, {bool withYear = true}) {
    final date = value is DateTime
        ? value
        : DateTime.tryParse(value?.toString() ?? '');

    if (date == null) return '--';

    final base = '${date.day} ${_months[date.month - 1]}';
    return withYear ? '$base ${date.year}' : base;
  }

  String _clock(dynamic value) {
    final dateTime = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
    if (dateTime == null) return '';

    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');

    return '$hour:$minute ${dateTime.hour >= 12 ? 'PM' : 'AM'}';
  }

  // The Malaysia date an aborted cycle ended. ended_at looks like
  // "2026-11-20T21:05:00+08:00"; keep the date part so it is not
  // shifted by time zone conversion.
  String? _endedDay(Map<String, dynamic> cycle) {
    final text = cycle['ended_at']?.toString();
    if (text == null || text.length < 10) return null;
    return text.substring(0, 10);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final name = widget.layer['display_name']?.toString() ?? 'Layer';
    final code = widget.layer['code']?.toString() ?? '';

    return Scaffold(
      backgroundColor: GrowthColors.page,
      appBar: _buildAppBar(name, code),
      body: Column(
        children: [
          _buildTabBar(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(String name, String code) {
    return AppBar(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 0,
      iconTheme: const IconThemeData(color: GrowthColors.ink),
      leading: IconButton(
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
      ),
      title: Row(
        children: [
          GrowthStyle.iconChip(
            Icons.eco_rounded,
            GrowthColors.accentStrong,
            GrowthColors.accentSoft,
            size: 38,
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: GrowthStyle.text(
                  size: 17,
                  weight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              Text(
                'Camera $code',
                style: GrowthStyle.text(
                  size: 12,
                  weight: FontWeight.w500,
                  color: GrowthColors.muted,
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, color: GrowthColors.body),
        ),
        const SizedBox(width: 6),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: GrowthColors.line),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GrowthColors.line),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: GrowthColors.accent,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        labelColor: Colors.white,
        unselectedLabelColor: GrowthColors.body,
        labelStyle: GrowthStyle.text(
          size: 13,
          weight: FontWeight.w700,
          color: Colors.white,
        ),
        unselectedLabelStyle: GrowthStyle.text(
          size: 13,
          weight: FontWeight.w600,
          color: GrowthColors.body,
        ),
        tabs: const [
          Tab(text: 'Overview'),
          Tab(text: 'History'),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: GrowthColors.accent),
      );
    }

    if (_error != null && _detail == null) {
      return _buildErrorState();
    }

    return TabBarView(
      controller: _tabController,
      children: [_buildOverviewTab(), _buildHistoryTab()],
    );
  }

  // ============================================================
  // TAB 1: OVERVIEW
  // ============================================================

  Widget _buildOverviewTab() {
    final cycle = _cycle;

    return RefreshIndicator(
      color: GrowthColors.accent,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: cycle == null
            ? [_buildNoCycleState()]
            : [
                if (widget.readOnly) ...[
                  _buildPastCycleBanner(cycle),
                  const SizedBox(height: 14),
                ],
                _buildCycleCard(cycle),
                const SizedBox(height: 16),
                _buildLatestPhotoCard(),
                const SizedBox(height: 26),
                _sectionTitle('Canopy', 'Latest measured values'),
                const SizedBox(height: 12),
                _buildStatsGrid(),
                const SizedBox(height: 26),
                _sectionTitle('Trends', 'Day by day since transplant'),
                const SizedBox(height: 12),
                for (final chart in _trendCharts) ...[
                  _buildChartCard(chart),
                  const SizedBox(height: 14),
                ],
                _buildFootnote(),
              ],
      ),
    );
  }

  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GrowthStyle.text(
            size: 18,
            weight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: GrowthStyle.text(
            size: 12.5,
            weight: FontWeight.w400,
            color: GrowthColors.muted,
          ),
        ),
      ],
    );
  }

  // ── Past cycle banner (Growth History, read only) ──────────

  Widget _buildPastCycleBanner(Map<String, dynamic> cycle) {
    final isAborted = cycle['status']?.toString() == 'ABORTED';

    final text = isAborted
        ? 'Past cycle, aborted on ${_date(_endedDay(cycle))}'
        : 'Past cycle, harvested on ${_date(cycle['harvest_date'])}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isAborted ? GrowthColors.redSoft : GrowthColors.amberSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_clock_outlined,
            size: 18,
            color: isAborted ? GrowthColors.red : GrowthColors.amber,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$text  ·  view only',
              style: GrowthStyle.text(
                size: 12.5,
                weight: FontWeight.w600,
                color: GrowthColors.body,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Cycle card ─────────────────────────────────────────────

  Widget _buildCycleCard(Map<String, dynamic> cycle) {
    final isHarvested = cycle['status']?.toString() == 'HARVESTED';
    final isAborted = cycle['status']?.toString() == 'ABORTED';
    final day = cycle['current_day'];

    final weight = _num(cycle['final_weight_g']);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: GrowthStyle.card(radius: 22),
      child: Row(
        children: [
          // Day badge
          Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF52C48F), Color(0xFF86DDB6)],
              ),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'DAY',
                  style: GrowthStyle.text(
                    size: 11,
                    weight: FontWeight.w800,
                    color: Colors.white.withOpacity(0.9),
                    letterSpacing: 1.4,
                  ),
                ),
                Text(
                  '${day ?? '--'}',
                  style: GrowthStyle.text(
                    size: 32,
                    weight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.05,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isAborted)
                  GrowthStyle.pill(
                    'Aborted',
                    GrowthColors.red,
                    GrowthColors.redSoft,
                  )
                else
                  GrowthStyle.pill(
                    isHarvested ? 'Harvested' : 'Growing',
                    isHarvested
                        ? GrowthColors.amber
                        : GrowthColors.accentStrong,
                    isHarvested
                        ? GrowthColors.amberSoft
                        : GrowthColors.accentSoft,
                  ),
                const SizedBox(height: 12),
                _infoLine(
                  Icons.event_rounded,
                  'Transplanted ${_date(cycle['transplant_date'])}',
                ),
                const SizedBox(height: 6),
                _infoLine(
                  Icons.spa_rounded,
                  '${cycle['plant_count'] ?? '--'} plants  \u00B7  '
                  '${cycle['variety'] ?? 'lettuce'}',
                ),
                if (isHarvested) ...[
                  const SizedBox(height: 6),
                  _infoLine(
                    Icons.agriculture_rounded,
                    'Harvested ${_date(cycle['harvest_date'])}'
                    '${weight == null ? '' : '  \u00B7  ${_thousands(weight)} g'}',
                  ),
                ],
                if (isAborted) ...[
                  const SizedBox(height: 6),
                  _infoLine(
                    Icons.block_rounded,
                    'Aborted ${_date(_endedDay(cycle))}',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoLine(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 15, color: GrowthColors.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w500,
              color: GrowthColors.body,
            ),
          ),
        ),
      ],
    );
  }

  // ── Latest photo ───────────────────────────────────────────

  Widget _buildLatestPhotoCard() {
    // The latest photo up to the ready date
    final withPhoto = _cycleDays.where((d) => d['image'] != null).toList();

    if (withPhoto.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: GrowthStyle.card(),
        child: Row(
          children: [
            GrowthStyle.iconChip(
              widget.readOnly
                  ? Icons.no_photography_outlined
                  : Icons.hourglass_empty_rounded,
              GrowthColors.accentStrong,
              GrowthColors.accentSoft,
              size: 46,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                widget.readOnly
                    ? 'No images'
                    : 'No photo in this cycle yet. Cameras take a photo every day at 8:00 PM.',
                style: GrowthStyle.text(
                  size: 13,
                  weight: FontWeight.w400,
                  color: GrowthColors.body,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final latest = withPhoto.last;
    final image = Map<String, dynamic>.from(latest['image'] as Map);

    final overlay = image['overlay_url']?.toString();
    final hasOverlay = overlay != null && overlay.isNotEmpty;
    final String path = (_heroOverlay && overlay != null && overlay.isNotEmpty)
        ? overlay
        : image['image_url'].toString();

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: GrowthStyle.card(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: () => _openQuickView(withPhoto, withPhoto.length - 1),
                  child: _networkImage(path),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: _darkChip('Day ${latest['day']}  \u00B7  Latest'),
                ),
                if (hasOverlay)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: _overlaySwitch(
                      showOverlay: _heroOverlay,
                      onTap: () => setState(() => _heroOverlay = !_heroOverlay),
                    ),
                  ),
              ],
            ),
          ),
          // The canopy figures below then come from an earlier day
          if (isPhotoProblem(latest['photo_quality']))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: photoProblemNote(
                latest['photo_quality'],
                detail: 'The canopy figures below do not use this photo.',
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: GrowthColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${_date(latest['date'], withYear: false)}, ${_clock(image['captured_at'])}',
                    style: GrowthStyle.text(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: GrowthColors.body,
                    ),
                  ),
                ),
                Text(
                  'Tap to open Quick View',
                  style: GrowthStyle.text(
                    size: 11.5,
                    weight: FontWeight.w500,
                    color: GrowthColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Stats ──────────────────────────────────────────────────

  Widget _buildStatsGrid() {
    final summary = _summary ?? const {};

    final latestCm2 = _num(summary['latest_cm2']);
    final growth = _num(summary['growth_cm2_per_day']);
    final growthAvg = _num(summary['growth_3day_avg_cm2']);
    final growthPct = _num(summary['growth_pct']);
    final latestDay = summary['latest_day'];
    final photoDays = (summary['photo_days'] as num?)?.toInt() ?? 0;
    final validDays =
        (summary['valid_photo_days'] as num?)?.toInt() ?? photoDays;

    String growthText = '--';
    if (growth != null) {
      growthText = '${growth >= 0 ? '+' : ''}${growth.toStringAsFixed(1)}';
    }

    // The 3-day average only means something once 3 growth values exist
    // (photos on 4 days). Before that it would just repeat the same number,
    // so show only the change versus the previous day.
    String growthSub = 'Needs photos on two days';
    if (growth != null) {
      final pct = growthPct == null
          ? ''
          : '${growthPct >= 0 ? '+' : ''}${growthPct.toStringAsFixed(1)}% '
                '${growthComparedWith(latestDay, summary['growth_from_day'])}';

      growthSub = (validDays >= 4 && growthAvg != null)
          ? '3-day avg ${growthAvg >= 0 ? '+' : ''}${growthAvg.toStringAsFixed(1)}  \u00B7  $pct'
          : pct;
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Green pixels on the left, canopy area on the right
            Expanded(
              child: _statTile(
                icon: Icons.grain_rounded,
                color: GrowthColors.teal,
                background: GrowthColors.tealSoft,
                label: 'Green pixels',
                value: _thousands(summary['latest_pixels']),
                unit: '',
                sub: latestDay == null
                    ? 'No measurement yet'
                    : 'Day $latestDay',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statTile(
                icon: Icons.crop_free_rounded,
                color: GrowthColors.accentStrong,
                background: GrowthColors.accentSoft,
                label: 'Canopy area',
                value: latestCm2 == null ? '--' : latestCm2.toStringAsFixed(1),
                unit: 'cm\u00B2',
                sub: latestDay == null
                    ? 'No measurement yet'
                    : 'Day $latestDay  \u00B7  approx.',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _statTile(
                icon: growth != null && growth < 0
                    ? Icons.trending_down_rounded
                    : Icons.trending_up_rounded,
                color: growth != null && growth < 0
                    ? GrowthColors.red
                    : GrowthColors.accentStrong,
                background: growth != null && growth < 0
                    ? GrowthColors.redSoft
                    : GrowthColors.accentSoft,
                label: 'Growth rate',
                value: growthText,
                unit: 'cm\u00B2/day',
                sub: growthSub,
                valueColor: growth != null && growth < 0
                    ? GrowthColors.red
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _statTile(
                icon: Icons.photo_library_outlined,
                color: GrowthColors.blue,
                background: GrowthColors.blueSoft,
                label: 'Days with photos',
                value: '$photoDays',
                unit: '/ ${summary['total_days'] ?? 0}',
                sub: 'Days recorded in cycle',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statTile({
    required IconData icon,
    required Color color,
    required Color background,
    required String label,
    required String value,
    required String unit,
    required String sub,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GrowthStyle.iconChip(icon, color, background, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: GrowthStyle.text(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: GrowthColors.body,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          RichText(
            text: TextSpan(
              children: [
                TextSpan(
                  text: value,
                  style: GrowthStyle.text(
                    size: 24,
                    weight: FontWeight.w800,
                    color: valueColor ?? GrowthColors.ink,
                    letterSpacing: -0.5,
                  ),
                ),
                if (unit.isNotEmpty)
                  TextSpan(
                    text: ' $unit',
                    style: GrowthStyle.text(
                      size: 12,
                      weight: FontWeight.w500,
                      color: GrowthColors.muted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GrowthStyle.text(
              size: 11.5,
              weight: FontWeight.w400,
              color: GrowthColors.muted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  // ── Charts ─────────────────────────────────────────────────

  // The charts on the Trends card, top to bottom.
  // To add a graph, add one more _TrendChart here.
  List<_TrendChart> get _trendCharts => [
    _TrendChart(
      title: 'Green Pixels',
      valueKey: 'chart_pixels',
      rawKey: 'canopy_pixels',
      color: GrowthColors.teal,
      unit: ' px',
      format: _thousands,
      emptyText: 'Canopy data appears after the first photo of this cycle.',
    ),
  ];

  Widget _buildChartCard(_TrendChart chart) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            chart.title,
            style: GrowthStyle.text(size: 13.5, weight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          SizedBox(height: 230, child: _buildLineChart(chart)),
          _buildChartLegend(chart),
        ],
      ),
    );
  }

  // The value the chart draws for a day (null = nothing to draw). Days with
  // a photo problem carry the server's estimate. A server that does not know
  // photo problems yet only sends the measured value.
  double? _chartValue(Map<String, dynamic> day, _TrendChart chart) => _num(
    day.containsKey(chart.valueKey) ? day[chart.valueKey] : day[chart.rawKey],
  );

  // Explains the dashed line and the gaps; only shown when there are any
  Widget _buildChartLegend(_TrendChart chart) {
    final filled = _cycleDays.any((d) => d['is_filled'] == true);
    final gaps = _cycleDays
        .where(
          (d) =>
              isPhotoProblem(d['photo_quality']) &&
              _chartValue(d, chart) == null,
        )
        .map((d) => 'Day ${d['day']}')
        .toList();

    if (!filled && gaps.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (filled)
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                chartLegendItem('Measured', chart.color),
                chartLegendItem(
                  'Estimated (photo problem)',
                  chart.color,
                  dashed: true,
                ),
              ],
            ),
          if (filled && gaps.isNotEmpty) const SizedBox(height: 6),
          if (gaps.isNotEmpty)
            Text(
              'No value for ${gaps.join(', ')} (photo problem)',
              style: GrowthStyle.text(
                size: 11.5,
                weight: FontWeight.w500,
                color: GrowthColors.muted,
              ),
            ),
        ],
      ),
    );
  }
  Widget _chartEmpty(String text) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.show_chart_rounded,
            size: 34,
            color: GrowthColors.accentMid,
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: GrowthStyle.text(
              size: 12.5,
              weight: FontWeight.w400,
              color: GrowthColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  double _dayInterval(double minX, double maxX) {
    final range = maxX - minX;
    return math.max(1, (range / 6).ceil()).toDouble();
  }

  Widget _dayLabel(double value, TitleMeta meta) {
    if (value != value.roundToDouble()) return const SizedBox.shrink();

    return SideTitleWidget(
      meta: meta,
      child: Text(
        'D${value.toInt()}',
        style: GrowthStyle.text(
          size: 10.5,
          weight: FontWeight.w500,
          color: GrowthColors.muted,
        ),
      ),
    );
  }

  Widget _valueLabel(double value, TitleMeta meta) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Text(
        _compact(value),
        textAlign: TextAlign.right,
        style: GrowthStyle.text(
          size: 10.5,
          weight: FontWeight.w400,
          color: GrowthColors.muted,
        ),
      ),
    );
  }

  Widget _buildLineChart(_TrendChart chart) {
    final lineColor = chart.color;
    final spots = <FlSpot>[]; // every point, measured or estimated
    final filledDays = <double>{}; // x of the estimated points
    final shownDays = <double>[]; // also days left out: they stay visible gaps

    for (final day in _cycleDays) {
      final x = _num(day['day']);
      if (x == null) continue;

      final y = _chartValue(day, chart);

      if (y != null) {
        spots.add(FlSpot(x, y));
        if (day['is_filled'] == true) filledDays.add(x);
      }

      if (y != null || isPhotoProblem(day['photo_quality'])) shownDays.add(x);
    }

    if (spots.isEmpty) {
      return _chartEmpty(chart.emptyText);
    }

    // Measured days: one solid line, broken where days are estimated.
    // Estimated days: a dashed line from the measured day before to the
    // measured day after them.
    final measured = <FlSpot>[];
    final dashedRuns = <List<FlSpot>>[];

    for (int i = 0; i < spots.length; i++) {
      final isFilled = filledDays.contains(spots[i].x);
      final previousFilled = i > 0 && filledDays.contains(spots[i - 1].x);

      if (isFilled) {
        if (!previousFilled) {
          dashedRuns.add([if (i > 0) spots[i - 1]]);
          measured.add(FlSpot.nullSpot);
        }
        dashedRuns.last.add(spots[i]);
      } else {
        if (previousFilled) dashedRuns.last.add(spots[i]);
        measured.add(spots[i]);
      }
    }

    final minX = math.max(0.0, shownDays.first - 1);
    final maxX = shownDays.last + 1;
    final maxValue = spots.map((s) => s.y).reduce(math.max);
    final maxY = maxValue <= 0 ? 1.0 : maxValue * 1.18;
    final interval = _dayInterval(minX, maxX);

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: maxY / 4,
          getDrawingHorizontalLine: (value) =>
              FlLine(color: GrowthColors.line, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: maxY / 4,
              getTitlesWidget: _valueLabel,
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: interval,
              getTitlesWidget: _dayLabel,
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            fitInsideVertically: true,
            fitInsideHorizontally: true,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                final isFilled = filledDays.contains(spot.x);

                // The ends of a dashed line are measured days, which the
                // solid line already describes
                if (spot.barIndex > 0 && !isFilled) return null;

                return LineTooltipItem(
                  'Day ${spot.x.toInt()}\n${chart.format(spot.y)}${chart.unit}'
                  '${isFilled ? '\nEstimated (photo problem)' : ''}',
                  GrowthStyle.text(
                    size: 12,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: measured,
            isCurved: true,
            curveSmoothness: 0.25,
            preventCurveOverShooting: true,
            color: lineColor,
            barWidth: 3.5,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) {
                return FlDotCirclePainter(
                  radius: 4,
                  color: lineColor,
                  strokeWidth: 2.5,
                  strokeColor: Colors.white,
                );
              },
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  lineColor.withOpacity(0.25),
                  lineColor.withOpacity(0.0),
                ],
              ),
            ),
          ),
          for (final run in dashedRuns)
            LineChartBarData(
              spots: run,
              isCurved: true,
              curveSmoothness: 0.25,
              preventCurveOverShooting: true,
              color: lineColor,
              barWidth: 2.5,
              dashArray: [4, 3], // short: the days are close together
              dotData: FlDotData(
                show: true,
                checkToShowDot: (spot, bar) => filledDays.contains(spot.x),
                getDotPainter: (spot, percent, bar, index) {
                  return FlDotCirclePainter(
                    radius: 4,
                    color: Colors.white,
                    strokeWidth: 2,
                    strokeColor: lineColor,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFootnote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GrowthColors.blueSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: GrowthColors.blue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Canopy area is an estimate from a fixed side-angle camera. '
              'Day-to-day changes can move a little when leaves turn in or '
              'out of view, so look at the trend over several days, and '
              'compare a layer with itself, not with other layers.',
              style: GrowthStyle.text(
                size: 11.5,
                weight: FontWeight.w400,
                color: GrowthColors.body,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 2: HISTORY
  // ============================================================

  Widget _buildHistoryTab() {
    if (_cycle == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [_buildNoCycleState()],
      );
    }

    final days = _filteredDays.reversed.toList();

    // Cards above the day list
    final header = <Widget>[
      if (widget.readOnly) ...[
        _buildPastCycleBanner(_cycle!),
        const SizedBox(height: 14),
      ],
      _buildFilterCard(days),
      const SizedBox(height: 16),
    ];

    // Built lazily: a day card (and its photo) is only created when it
    // scrolls into view, so a long cycle does not load every photo at once.
    return RefreshIndicator(
      color: GrowthColors.accent,
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        itemCount: header.length + (days.isEmpty ? 1 : days.length),
        itemBuilder: (context, index) {
          if (index < header.length) return header[index];

          if (days.isEmpty) {
            return SizedBox(
              height: 220,
              child: _chartEmpty(
                _filterActive
                    ? 'No days match this filter.'
                    : 'No days recorded in this cycle yet.',
              ),
            );
          }

          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: _buildHistoryEntry(days[index - header.length]),
          );
        },
      ),
    );
  }

  // Date range, "photos only" switch, and the Quick View button
  Widget _buildFilterCard(List<Map<String, dynamic>> shownDays) {
    final total = _days.length;
    final withPhoto = shownDays.where((d) => d['image'] != null).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GrowthStyle.iconChip(
                Icons.filter_alt_outlined,
                GrowthColors.accentStrong,
                GrowthColors.accentSoft,
                size: 34,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Filter by date',
                      style: GrowthStyle.text(
                        size: 14.5,
                        weight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Showing ${shownDays.length} of $total days  \u00B7  $withPhoto with photos',
                      style: GrowthStyle.text(
                        size: 11.5,
                        weight: FontWeight.w400,
                        color: GrowthColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (_filterActive)
                TextButton(
                  onPressed: () {
                    setState(() {
                      _filterFrom = null;
                      _filterTo = null;
                      _photosOnly = false;
                    });
                  },
                  child: Text(
                    'Clear',
                    style: GrowthStyle.text(
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: GrowthColors.accentStrong,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _dateButton('From', _filterFrom, true)),
              const SizedBox(width: 10),
              Expanded(child: _dateButton('To', _filterTo, false)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _presetChip('Last 7 days', 7),
              _presetChip('Last 3 days', 3),
              FilterChip(
                label: Text(
                  'Photos only',
                  style: GrowthStyle.text(
                    size: 12,
                    weight: FontWeight.w600,
                    color: _photosOnly
                        ? GrowthColors.accentStrong
                        : GrowthColors.body,
                  ),
                ),
                selected: _photosOnly,
                showCheckmark: false,
                backgroundColor: GrowthColors.page,
                selectedColor: GrowthColors.accentSoft,
                side: BorderSide(
                  color: _photosOnly
                      ? GrowthColors.accentMid
                      : GrowthColors.line,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                onSelected: (value) => setState(() => _photosOnly = value),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: GrowthStyle.primaryButton,
              onPressed: withPhoto == 0
                  ? null
                  : () => _openQuickView(
                      shownDays.reversed
                          .where((d) => d['image'] != null)
                          .toList(),
                      0,
                    ),
              icon: const Icon(Icons.slideshow_rounded, size: 20),
              label: Text(
                'Quick View',
                style: GrowthStyle.text(
                  size: 14,
                  weight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              'Step through the days one by one with the mouse wheel or \u2191 \u2193 keys',
              textAlign: TextAlign.center,
              style: GrowthStyle.text(
                size: 11,
                weight: FontWeight.w400,
                color: GrowthColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateButton(String label, DateTime? value, bool isFrom) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _pickFilterDate(isFrom),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: GrowthColors.page,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: value == null ? GrowthColors.line : GrowthColors.accentMid,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: GrowthStyle.text(
                size: 11,
                weight: FontWeight.w600,
                color: GrowthColors.muted,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: value == null
                      ? GrowthColors.muted
                      : GrowthColors.accentStrong,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    value == null ? 'Any' : _date(value),
                    style: GrowthStyle.text(
                      size: 13,
                      weight: FontWeight.w700,
                      color: value == null
                          ? GrowthColors.muted
                          : GrowthColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetChip(String label, int days) {
    return ActionChip(
      label: Text(
        label,
        style: GrowthStyle.text(
          size: 12,
          weight: FontWeight.w600,
          color: GrowthColors.body,
        ),
      ),
      backgroundColor: GrowthColors.page,
      side: const BorderSide(color: GrowthColors.line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      onPressed: () {
        // Counted back from today, or from the last day of a finished cycle
        final end = _rangeEnd;

        setState(() {
          _filterFrom = end.subtract(Duration(days: days - 1));
          _filterTo = end;
        });
      },
    );
  }

  Future<void> _pickFilterDate(bool isFrom) async {
    final cycleStart =
        DateTime.tryParse(_cycle?['transplant_date']?.toString() ?? '') ??
        DateTime(2020);

    // Today for a running cycle, the last recorded day for a finished one
    final last = _rangeEnd;

    var first = DateTime(cycleStart.year, cycleStart.month, cycleStart.day);
    if (first.isAfter(last)) first = last;

    DateTime initial =
        (isFrom ? _filterFrom : _filterTo) ?? (isFrom ? first : last);

    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: GrowthColors.accent,
              onPrimary: Colors.white,
              onSurface: GrowthColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isFrom) {
        _filterFrom = picked;
        if (_filterTo != null && _filterTo!.isBefore(picked)) {
          _filterTo = picked;
        }
      } else {
        _filterTo = picked;
        if (_filterFrom != null && _filterFrom!.isAfter(picked)) {
          _filterFrom = picked;
        }
      }
    });
  }

  Widget _dayBadge(dynamic day, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: highlight ? GrowthColors.accent : GrowthColors.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        'Day $day',
        style: GrowthStyle.text(
          size: 12.5,
          weight: FontWeight.w800,
          color: highlight ? Colors.white : GrowthColors.accentStrong,
        ),
      ),
    );
  }

  Widget _buildHistoryEntry(Map<String, dynamic> entry) {
    final dayNumber = entry['day'] as int;
    final isHarvestDay = entry['is_harvest_day'] == true;

    final image = entry['image'] == null
        ? null
        : Map<String, dynamic>.from(entry['image'] as Map);

    // A day without a photo: one slim row
    if (image == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GrowthColors.line),
        ),
        child: Row(
          children: [
            _dayBadge(dayNumber),
            const SizedBox(width: 12),
            Text(
              _date(entry['date']),
              style: GrowthStyle.text(
                size: 13,
                weight: FontWeight.w600,
                color: GrowthColors.body,
              ),
            ),
            const Spacer(),
            const Icon(
              Icons.no_photography_outlined,
              size: 16,
              color: GrowthColors.muted,
            ),
            const SizedBox(width: 6),
            Text(
              'No photo',
              style: GrowthStyle.text(
                size: 12.5,
                weight: FontWeight.w500,
                color: GrowthColors.muted,
              ),
            ),
          ],
        ),
      );
    }

    final overlay = image['overlay_url']?.toString();
    final hasOverlay = overlay != null && overlay.isNotEmpty;
    final showOverlay = hasOverlay && _overlayDays.contains(dayNumber);
    final String path = (showOverlay && overlay != null)
        ? overlay
        : image['image_url'].toString();

    final cm2 = _num(entry['canopy_cm2']);
    final growthPct = _num(entry['growth_pct']);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: GrowthStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                _dayBadge(dayNumber, highlight: isHarvestDay),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${_date(entry['date'])}  \u00B7  ${_clock(image['captured_at'])}',
                    style: GrowthStyle.text(
                      size: 13,
                      weight: FontWeight.w600,
                      color: GrowthColors.body,
                    ),
                  ),
                ),
                if (isHarvestDay)
                  GrowthStyle.pill(
                    'Harvest',
                    GrowthColors.amber,
                    GrowthColors.amberSoft,
                  ),
                // Taken after the ready date (late harvest): shown, but
                // not part of the cycle's chart or summary
                if (entry['after_ready_date'] == true)
                  GrowthStyle.pill(
                    'After harvest',
                    GrowthColors.body,
                    GrowthColors.line,
                  ),
                if (_canEditMasks) ...[
                  if (entry['edit_status'] == 'ACTIVE') ...[
                    const SizedBox(width: 6),
                    maskTag('EDITED'),
                  ] else if (entry['edit_status'] == 'DRAFT') ...[
                    const SizedBox(width: 6),
                    maskTag('DRAFT'),
                  ],
                  if (entry['editable'] == true)
                    IconButton(
                      tooltip: 'Modify green mask',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _openMaskEditor(image['id'] as int),
                      icon: const Icon(
                        Icons.brush_outlined,
                        size: 19,
                        color: GrowthColors.accentStrong,
                      ),
                    ),
                ],
              ],
            ),
          ),
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  // Tap = open the photo large, and pinch to zoom
                  onTap: () => _openFullImage(
                    'Day $dayNumber',
                    path,
                    image['captured_at'],
                  ),
                  child: _networkImage(path),
                ),
                if (hasOverlay)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: _overlaySwitch(
                      showOverlay: showOverlay,
                      onTap: () {
                        setState(() {
                          if (showOverlay) {
                            _overlayDays.remove(dayNumber);
                          } else {
                            _overlayDays.add(dayNumber);
                          }
                        });
                      },
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            // The numbers of a dark or dim photo are not real
            child: isPhotoProblem(entry['photo_quality'])
                ? photoProblemNote(
                    entry['photo_quality'],
                    detail: 'No canopy value for this day.',
                  )
                : Row(
                    children: [
                      // Green pixels on the left, canopy area on the right
                      Expanded(
                        child: _miniStat(
                          'Green pixels',
                          _thousands(entry['canopy_pixels']),
                        ),
                      ),
                      Expanded(
                        child: _miniStat(
                          'Canopy area',
                          cm2 == null
                              ? '--'
                              : '${cm2.toStringAsFixed(1)} cm\u00B2',
                        ),
                      ),
                      Expanded(
                        child: _miniStat(
                          'Change',
                          growthPct == null
                              ? '--'
                              : '${growthPct >= 0 ? '+' : ''}${growthPct.toStringAsFixed(1)}%',
                          color: growthPct != null && growthPct < 0
                              ? GrowthColors.red
                              : GrowthColors.accentStrong,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _miniStat(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GrowthStyle.text(
            size: 11,
            weight: FontWeight.w500,
            color: GrowthColors.muted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GrowthStyle.text(
            size: 14.5,
            weight: FontWeight.w800,
            color: color ?? GrowthColors.ink,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // SHARED PIECES
  // ============================================================

  // entries: days that have a photo, oldest first
  void _openQuickView(List<Map<String, dynamic>> entries, int startIndex) {
    if (entries.isEmpty) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => QuickViewPage(
          layerName: widget.layer['display_name']?.toString() ?? 'Layer',
          entries: entries,
          startIndex: startIndex,
        ),
      ),
    );
  }

  // Full-screen photo with pinch-to-zoom (same as the Growth Monitoring page)
  void _openFullImage(String title, String path, dynamic capturedAt) {
    final url = LayerService.imageUrl(path);
    final when = _clock(capturedAt);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(
              when.isEmpty ? title : '$title  \u00B7  $when',
              style: GrowthStyle.text(
                size: 14.5,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Image.network(url, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Widget _networkImage(String path) {
    final url = LayerService.imageUrl(path);

    // Decode at about screen size, not the full camera resolution,
    // so a long list of photos uses much less memory
    final media = MediaQuery.of(context);
    final decodeWidth =
        (media.size.width * media.devicePixelRatio).round().clamp(320, 1600);

    return Image.network(
      url,
      key: ValueKey(url),
      fit: BoxFit.cover,
      width: double.infinity,
      cacheWidth: decodeWidth,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;

        return Container(
          color: GrowthColors.page,
          alignment: Alignment.center,
          child: const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: GrowthColors.accent,
            ),
          ),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return Container(
          color: GrowthColors.page,
          alignment: Alignment.center,
          child: const Icon(
            Icons.broken_image_outlined,
            size: 30,
            color: GrowthColors.muted,
          ),
        );
      },
    );
  }

  Widget _darkChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: GrowthStyle.text(
          size: 11.5,
          weight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _overlaySwitch({
    required bool showOverlay,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.black.withOpacity(0.5),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                showOverlay ? Icons.photo_outlined : Icons.layers_rounded,
                size: 14,
                color: Colors.white,
              ),
              const SizedBox(width: 6),
              Text(
                showOverlay ? 'Photo' : 'Canopy',
                style: GrowthStyle.text(
                  size: 11.5,
                  weight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoCycleState() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: GrowthStyle.card(),
      child: Column(
        children: [
          GrowthStyle.iconChip(
            Icons.eco_rounded,
            GrowthColors.accentStrong,
            GrowthColors.accentSoft,
            size: 64,
          ),
          const SizedBox(height: 14),
          Text(
            widget.readOnly ? 'Cycle not found' : 'No growing cycle yet',
            style: GrowthStyle.text(size: 16, weight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            widget.readOnly
                ? 'This past cycle could not be loaded for this layer.'
                : 'Start a cycle for this layer on the Growth Monitoring page. '
                      'Its daily photos and canopy trends will appear here.',
            textAlign: TextAlign.center,
            style: GrowthStyle.text(
              size: 13,
              weight: FontWeight.w400,
              color: GrowthColors.muted,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 34,
              color: GrowthColors.red,
            ),
            const SizedBox(height: 10),
            Text(
              _error ?? 'Unable to load layer details.',
              textAlign: TextAlign.center,
              style: GrowthStyle.text(
                size: 13.5,
                weight: FontWeight.w400,
                color: GrowthColors.body,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: _load,
              style: GrowthStyle.outlinedButton,
              child: Text(
                'Retry',
                style: GrowthStyle.text(
                  size: 13,
                  weight: FontWeight.w700,
                  color: GrowthColors.accentStrong,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// One line chart on the Trends card: which day value it plots and how.
class _TrendChart {
  final String title;
  final String valueKey; // field of a day entry, e.g. 'chart_pixels'
  final String rawKey; // used when the server does not send valueKey
  final Color color;
  final String unit; // shown after the value in the tooltip
  final String Function(double value) format;
  final String emptyText;

  const _TrendChart({
    required this.title,
    required this.valueKey,
    required this.rawKey,
    required this.color,
    required this.unit,
    required this.format,
    required this.emptyText,
  });
}
