import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import '../../../../commons/widgets/drawer/web_drawer.dart';
import '../../../../commons/widgets/layouts/site_layout.dart';
import '../../../../utils/constants/colors.dart';
import '../../controllers/fleet/fleet_controller.dart';
import '../../models/fleet_driver_model.dart';
import '../../models/fleet_truck_model.dart';

class FleetManagementScreen extends StatefulWidget {
  final int initialTabIndex;

  const FleetManagementScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FleetController fleetCtrl = FleetController.instance;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    fleetCtrl.startFleetStreams();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    final isDesktop = SiteLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: bgColor,
      drawer: isDesktop ? const WebDrawer() : null,
      appBar: AppBar(
        elevation: 0.5,
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        iconTheme: IconThemeData(color: isDark ? Colors.white : const Color(0xFF0F172A)),
        leading: Padding(
          padding: const EdgeInsets.only(left: 12.0),
          child: Center(
            child: InkWell(
              onTap: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  Get.back();
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.1) : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? Colors.white.withValues(alpha: 0.15) : Colors.grey.shade300,
                  ),
                ),
                child: Icon(
                  Iconsax.arrow_left_2,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  size: 20,
                ),
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Corporate Fleet Hub',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            Obx(() => Text(
                  '${fleetCtrl.trucks.length} Trucks • ${fleetCtrl.drivers.length} Drivers registered',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                )),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AvailColors.primary,
          unselectedLabelColor: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
          indicatorColor: AvailColors.primary,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: [
            Obx(() => Tab(
                  icon: const Icon(Iconsax.truck_fast, size: 18),
                  text: 'Fleet Trucks (${fleetCtrl.trucks.length})',
                )),
            Obx(() => Tab(
                  icon: const Icon(Iconsax.people, size: 18),
                  text: 'Driver Roster (${fleetCtrl.drivers.length})',
                )),
          ],
        ),
      ),
      body: ResponsiveContentContainer(
        maxWidth: 1100,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildTrucksTab(isDark),
            _buildDriversTab(isDark),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AvailColors.primary,
        onPressed: () {
          if (_tabController.index == 0) {
            _showAddEditTruckSheet(context);
          } else {
            _showAddEditDriverSheet(context);
          }
        },
        icon: const Icon(Icons.add, color: Colors.black),
        label: Text(
          _tabController.index == 0 ? 'Add Truck' : 'Add Driver',
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: FLEET TRUCKS
  // ===========================================================================

  Widget _buildTrucksTab(bool isDark) {
    return Obx(() {
      final trucks = fleetCtrl.trucks;

      return CustomScrollView(
        slivers: [
          // Stats Strip
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _buildStatCard(
                    title: 'Total',
                    count: '${trucks.length}',
                    color: Colors.blue,
                    icon: Iconsax.truck,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'Available',
                    count: '${fleetCtrl.availableTrucks.length}',
                    color: const Color(0xFF10B981),
                    icon: Iconsax.tick_circle,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'On Trip',
                    count: '${fleetCtrl.onTripTrucks.length}',
                    color: Colors.purple,
                    icon: Iconsax.routing,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'Maintenance',
                    count: '${fleetCtrl.maintenanceTrucks.length}',
                    color: Colors.orange,
                    icon: Iconsax.danger,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ),

          if (trucks.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyStateWidget(
                icon: Iconsax.truck_fast,
                title: 'No Trucks Registered Yet',
                description:
                    'Add your commercial trucks to your corporate fleet to start assigning them to available freight jobs.',
                buttonText: 'Add First Truck',
                onPressed: () => _showAddEditTruckSheet(context),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final truck = trucks[index];
                    return _buildTruckCard(truck, isDark);
                  },
                  childCount: trucks.length,
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildTruckCard(FleetTruckModel truck, bool isDark) {
    Color statusColor;
    String statusLabel;
    switch (truck.status.toLowerCase()) {
      case 'available':
        statusColor = const Color(0xFF10B981);
        statusLabel = 'Available';
        break;
      case 'on_trip':
        statusColor = Colors.purple;
        statusLabel = 'On Trip';
        break;
      case 'maintenance':
        statusColor = Colors.orange;
        statusLabel = 'Maintenance';
        break;
      default:
        statusColor = Colors.grey;
        statusLabel = truck.status;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: Name, Status badge & More Menu
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        truck.truckName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (truck.truckModel.isNotEmpty)
                        Text(
                          truck.truckModel,
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (val) {
                    if (val == 'edit') {
                      _showAddEditTruckSheet(context, truck: truck);
                    } else if (val == 'reset_available') {
                      fleetCtrl.resetTruckStatus(truck.id);
                    } else if (val == 'unassign') {
                      _confirmUnassign(
                        title: 'Unassign Driver',
                        message: 'Are you sure you want to unassign ${truck.assignedDriverName} from ${truck.truckName}? This vehicle will become an unassigned pool truck.',
                        onConfirm: () => fleetCtrl.unassignDriverFromTruck(truck.id),
                      );
                    } else if (val == 'maintenance') {
                      fleetCtrl.toggleTruckMaintenance(truck);
                    } else if (val == 'delete') {
                      _confirmDelete(
                        title: 'Delete Truck',
                        message: 'Are you sure you want to remove ${truck.truckName} (${truck.licensePlate}) from your fleet?',
                        onConfirm: () => fleetCtrl.deleteTruck(truck.id),
                      );
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Iconsax.edit_2, size: 18),
                          SizedBox(width: 8),
                          Text('Edit Details'),
                        ],
                      ),
                    ),
                    if (truck.isOnTrip)
                      const PopupMenuItem(
                        value: 'reset_available',
                        child: Row(
                          children: [
                            Icon(Icons.refresh, size: 18, color: Color(0xFF10B981)),
                            SizedBox(width: 8),
                            Text('Mark Available', style: TextStyle(color: Color(0xFF10B981))),
                          ],
                        ),
                      ),
                    if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty)
                      const PopupMenuItem(
                        value: 'unassign',
                        child: Row(
                          children: [
                            Icon(Icons.link_off, size: 18, color: Colors.orange),
                            SizedBox(width: 8),
                            Text('Unassign Driver', style: TextStyle(color: Colors.orange)),
                          ],
                        ),
                      ),
                    PopupMenuItem(
                      value: 'maintenance',
                      child: Row(
                        children: [
                          Icon(Iconsax.danger, size: 18, color: Colors.orange),
                          const SizedBox(width: 8),
                          Text(truck.isInMaintenance ? 'Mark Available' : 'Mark Maintenance'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Iconsax.trash, size: 18, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Remove Truck', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Plate & Specs Tags
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                // Plate Tag (Ghana vehicle plate style)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.credit_card, size: 12, color: AvailColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        truck.licensePlate,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildChip(Iconsax.box, _formatTruckType(truck.truckType)),
                _buildChip(Iconsax.weight, truck.capacity),
              ],
            ),

            const SizedBox(height: 12),

            // Assigned Driver Strip
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty)
                      ? Colors.blue.withValues(alpha: 0.3)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty)
                        ? Icons.lock
                        : Iconsax.user,
                    size: 16,
                    color: (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty)
                        ? Colors.blue
                        : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          truck.assignedDriverName != null && truck.assignedDriverName!.isNotEmpty
                              ? 'Dedicated Driver: ${truck.assignedDriverName}'
                              : 'Pool Truck (No Dedicated Driver)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: truck.assignedDriverName != null && truck.assignedDriverName!.isNotEmpty
                                ? (isDark ? Colors.blue.shade300 : Colors.blue.shade900)
                                : Colors.grey,
                          ),
                        ),
                        if (truck.assignedDriverPhone != null && truck.assignedDriverPhone!.isNotEmpty)
                          Text(
                            truck.assignedDriverPhone!,
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                      ],
                    ),
                  ),
                  if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _confirmUnassign(
                        title: 'Unassign Driver',
                        message: 'Are you sure you want to unassign ${truck.assignedDriverName} from ${truck.truckName}? This vehicle will become an unassigned pool truck.',
                        onConfirm: () => fleetCtrl.unassignDriverFromTruck(truck.id),
                      ),
                      icon: const Icon(Icons.link_off, size: 14, color: Colors.orange),
                      label: const Text('Unassign', style: TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold)),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 2: DRIVER ROSTER
  // ===========================================================================

  Widget _buildDriversTab(bool isDark) {
    return Obx(() {
      final drivers = fleetCtrl.drivers;

      return CustomScrollView(
        slivers: [
          // Stats Strip
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  _buildStatCard(
                    title: 'Total',
                    count: '${drivers.length}',
                    color: Colors.blue,
                    icon: Iconsax.people,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'Available',
                    count: '${fleetCtrl.availableDrivers.length}',
                    color: const Color(0xFF10B981),
                    icon: Iconsax.tick_circle,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'On Trip',
                    count: '${fleetCtrl.onTripDrivers.length}',
                    color: Colors.purple,
                    icon: Iconsax.routing,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildStatCard(
                    title: 'Off Duty',
                    count: '${fleetCtrl.offDutyDrivers.length}',
                    color: Colors.grey,
                    icon: Iconsax.close_circle,
                    isDark: isDark,
                  ),
                ],
              ),
            ),
          ),

          if (drivers.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyStateWidget(
                icon: Iconsax.user_add,
                title: 'No Drivers in Roster Yet',
                description:
                    'Add company drivers with their commercial license details to assign them to your fleet trucks and dispatch jobs.',
                buttonText: 'Add First Driver',
                onPressed: () => _showAddEditDriverSheet(context),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 90),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final driver = drivers[index];
                    return _buildDriverCard(driver, isDark);
                  },
                  childCount: drivers.length,
                ),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildDriverCard(FleetDriverModel driver, bool isDark) {
    Color statusColor;
    String statusLabel;
    switch (driver.status.toLowerCase()) {
      case 'available':
        statusColor = const Color(0xFF10B981);
        statusLabel = 'Available';
        break;
      case 'on_trip':
        statusColor = Colors.purple;
        statusLabel = 'On Trip';
        break;
      case 'off_duty':
        statusColor = Colors.grey;
        statusLabel = 'Off Duty';
        break;
      default:
        statusColor = Colors.grey;
        statusLabel = driver.status;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AvailColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    driver.fullName.isNotEmpty ? driver.fullName[0].toUpperCase() : 'D',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: AvailColors.primary, fontSize: 18),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver.fullName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        driver.phoneNumber,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (val) {
                    if (val == 'edit') {
                      _showAddEditDriverSheet(context, driver: driver);
                    } else if (val == 'reset_available') {
                      fleetCtrl.resetDriverStatus(driver.id);
                    } else if (val == 'unassign') {
                      _confirmUnassign(
                        title: 'Unassign Vehicle',
                        message: 'Are you sure you want to unassign vehicle ${driver.assignedTruckPlate} from ${driver.fullName}? Both will become floating pool units.',
                        onConfirm: () => fleetCtrl.unassignTruckFromDriver(driver.id),
                      );
                    } else if (val == 'toggle_status') {
                      fleetCtrl.toggleDriverStatus(driver);
                    } else if (val == 'delete') {
                      _confirmDelete(
                        title: 'Remove Driver',
                        message: 'Are you sure you want to remove ${driver.fullName} from your roster?',
                        onConfirm: () => fleetCtrl.deleteDriver(driver.id),
                      );
                    }
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Iconsax.edit_2, size: 18),
                          SizedBox(width: 8),
                          Text('Edit Details'),
                        ],
                      ),
                    ),
                    if (driver.isOnTrip)
                      const PopupMenuItem(
                        value: 'reset_available',
                        child: Row(
                          children: [
                            Icon(Icons.refresh, size: 18, color: Color(0xFF10B981)),
                            SizedBox(width: 8),
                            Text('Mark Available', style: TextStyle(color: Color(0xFF10B981))),
                          ],
                        ),
                      ),
                    if (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty)
                      const PopupMenuItem(
                        value: 'unassign',
                        child: Row(
                          children: [
                            Icon(Icons.link_off, size: 18, color: Colors.orange),
                            SizedBox(width: 8),
                            Text('Unassign Vehicle', style: TextStyle(color: Colors.orange)),
                          ],
                        ),
                      ),
                    PopupMenuItem(
                      value: 'toggle_status',
                      child: Row(
                        children: [
                          Icon(Iconsax.refresh, size: 18, color: Colors.blue),
                          const SizedBox(width: 8),
                          Text(driver.isOffDuty ? 'Mark Available' : 'Mark Off Duty'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Iconsax.trash, size: 18, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Remove Driver', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // License & Rating Strip
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _buildChip(Iconsax.card, 'License: ${driver.licenseNumber.isNotEmpty ? driver.licenseNumber : 'N/A'}'),
                _buildChip(Iconsax.security_user, driver.licenseClass),
                _buildChip(Iconsax.key, 'App PIN: ${driver.pin.isNotEmpty ? driver.pin : "123456"}', color: Colors.teal),
                _buildChip(Icons.star, '${driver.rating.toStringAsFixed(1)} ★ (${driver.completedTrips} trips)', color: Colors.amber),
              ],
            ),

            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty)
                      ? Colors.blue.withValues(alpha: 0.3)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty)
                        ? Icons.lock
                        : Iconsax.truck,
                    size: 16,
                    color: (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty)
                        ? Colors.blue
                        : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          driver.assignedTruckPlate != null && driver.assignedTruckPlate!.isNotEmpty
                              ? 'Dedicated Vehicle: ${driver.assignedTruckPlate}'
                              : 'Pool Driver (Floating Across Fleet)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: driver.assignedTruckPlate != null && driver.assignedTruckPlate!.isNotEmpty
                                ? (isDark ? Colors.blue.shade300 : Colors.blue.shade900)
                                : Colors.grey,
                          ),
                        ),
                        Text(
                          driver.assignedTruckPlate != null && driver.assignedTruckPlate!.isNotEmpty
                              ? 'Locked to this vehicle for trip assignments'
                              : 'Available for any unassigned pool truck',
                          style: const TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  if (driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _confirmUnassign(
                        title: 'Unassign Vehicle',
                        message: 'Are you sure you want to unassign vehicle ${driver.assignedTruckPlate} from ${driver.fullName}? Both will become floating pool units.',
                        onConfirm: () => fleetCtrl.unassignTruckFromDriver(driver.id),
                      ),
                      icon: const Icon(Icons.link_off, size: 14, color: Colors.orange),
                      label: const Text('Unassign', style: TextStyle(fontSize: 11, color: Colors.orange, fontWeight: FontWeight.bold)),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // ADD / EDIT TRUCK MODAL
  // ===========================================================================

  void _showAddEditTruckSheet(BuildContext context, {FleetTruckModel? truck}) {
    final formKey = GlobalKey<FormState>();
    final isEditing = truck != null;
    final previousDriverId = truck?.assignedDriverId;

    final nameCtrl = TextEditingController(text: truck?.truckName ?? '');
    final plateCtrl = TextEditingController(text: truck?.licensePlate ?? '');
    final modelCtrl = TextEditingController(text: truck?.truckModel ?? '');
    final capacityCtrl = TextEditingController(text: truck?.capacity ?? '30 Tons');
    String selectedTruckType = truck?.truckType ?? 'flatbed';
    String? selectedDriverId = truck?.assignedDriverId;

    final truckTypes = [
      {'val': 'flatbed', 'label': 'Flatbed Heavy Truck'},
      {'val': 'container', 'label': 'Container Carrier (20ft / 40ft)'},
      {'val': 'box_truck', 'label': 'Box Truck / Enclosed Cargo'},
      {'val': 'tipper', 'label': 'Tipper / Dump Truck'},
      {'val': 'tanker', 'label': 'Liquid Tanker'},
      {'val': 'heavy_rigid', 'label': 'Heavy Rigid Freight'},
      {'val': 'van', 'label': 'Cargo Van / Light Truck'},
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 24),
                        const SizedBox(width: 10),
                        Text(
                          isEditing ? 'Edit Fleet Truck' : 'Add New Truck to Fleet',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Form Fields
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Truck Name / Call-sign
                          TextFormField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Truck Name / Call Sign *',
                              hintText: 'e.g. Hauler #1 - Mercedes Actros',
                              prefixIcon: Icon(Iconsax.truck),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter a truck name' : null,
                          ),
                          const SizedBox(height: 14),

                          // License Plate
                          TextFormField(
                            controller: plateCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'License Plate Number *',
                              hintText: 'e.g. GW-4920-24',
                              prefixIcon: Icon(Icons.credit_card),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter vehicle license plate' : null,
                          ),
                          const SizedBox(height: 14),

                          // Truck Model
                          TextFormField(
                            controller: modelCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Vehicle Make & Model (Optional)',
                              hintText: 'e.g. Mercedes-Benz Actros 3340',
                              prefixIcon: Icon(Iconsax.info_circle),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Truck Type Dropdown
                          DropdownButtonFormField<String>(
                            initialValue: selectedTruckType,
                            decoration: const InputDecoration(
                              labelText: 'Truck Category / Type *',
                              prefixIcon: Icon(Iconsax.box),
                            ),
                            items: truckTypes
                                .map((t) => DropdownMenuItem(
                                      value: t['val'],
                                      child: Text(t['label']!, style: const TextStyle(fontSize: 13)),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setModalState(() => selectedTruckType = val);
                            },
                          ),
                          const SizedBox(height: 14),

                          // Capacity
                          TextFormField(
                            controller: capacityCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Load Capacity *',
                              hintText: 'e.g. 30 Tons, 40ft Container, 15 Tons',
                              prefixIcon: Icon(Iconsax.weight),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please specify load capacity' : null,
                          ),
                          const SizedBox(height: 14),

                          // Assign Dedicated Driver Dropdown
                          Obx(() {
                            final drivers = fleetCtrl.drivers;
                            return DropdownButtonFormField<String?>(
                              value: selectedDriverId,
                              decoration: const InputDecoration(
                                labelText: 'Dedicated Assigned Driver (Optional)',
                                hintText: 'Pair a dedicated driver to this truck',
                                prefixIcon: Icon(Iconsax.user),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('None (Pool Truck - Floating)', style: TextStyle(color: Colors.grey, fontSize: 13)),
                                ),
                                ...drivers.map((d) {
                                  final isDedicatedToOther = d.assignedTruckId != null &&
                                      d.assignedTruckId!.isNotEmpty &&
                                      d.assignedTruckId != truck?.id;
                                  final isDedicatedToThis = (d.id == selectedDriverId || (truck != null && d.assignedTruckId == truck.id));

                                  return DropdownMenuItem<String?>(
                                    value: d.id,
                                    enabled: !isDedicatedToOther,
                                    child: Text(
                                      isDedicatedToOther
                                          ? '${d.fullName} 🔒 (Paired to ${d.assignedTruckPlate ?? "another truck"})'
                                          : '${d.fullName} (${d.phoneNumber})${isDedicatedToThis ? " ✓ Currently Paired" : ""}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDedicatedToOther ? Colors.grey : null,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                              onChanged: (val) {
                                setModalState(() => selectedDriverId = val);
                              },
                            );
                          }),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Action Buttons
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              if (!formKey.currentState!.validate()) return;

                              final plate = plateCtrl.text.trim().toUpperCase();
                              final name = nameCtrl.text.trim();
                              final model = modelCtrl.text.trim();
                              final cap = capacityCtrl.text.trim();

                              FleetDriverModel? assignedDrv;
                              if (selectedDriverId != null) {
                                assignedDrv = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);
                              }

                              bool success;
                              if (isEditing) {
                                truck.truckName = name;
                                truck.licensePlate = plate;
                                truck.truckType = selectedTruckType;
                                truck.truckModel = model;
                                truck.capacity = cap;
                                truck.assignedDriverId = selectedDriverId;
                                truck.assignedDriverName = assignedDrv?.fullName;
                                truck.assignedDriverPhone = assignedDrv?.phoneNumber;
                                success = await fleetCtrl.updateTruck(truck, previousDriverId: previousDriverId);
                              } else {
                                success = await fleetCtrl.addTruck(
                                  truckName: name,
                                  licensePlate: plate,
                                  truckType: selectedTruckType,
                                  capacity: cap,
                                  truckModel: model,
                                  assignedDriverId: selectedDriverId,
                                  assignedDriverName: assignedDrv?.fullName,
                                  assignedDriverPhone: assignedDrv?.phoneNumber,
                                );
                              }

                              if (success && ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: Text(
                              isEditing ? 'Save Changes' : 'Add Truck to Fleet',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // ADD / EDIT DRIVER MODAL
  // ===========================================================================

  void _showAddEditDriverSheet(BuildContext context, {FleetDriverModel? driver}) {
    final formKey = GlobalKey<FormState>();
    final isEditing = driver != null;
    final previousTruckId = driver?.assignedTruckId;

    final nameCtrl = TextEditingController(text: driver?.fullName ?? '');
    final phoneCtrl = TextEditingController(text: driver?.phoneNumber ?? '');
    final licenseCtrl = TextEditingController(text: driver?.licenseNumber ?? '');
    final pinCtrl = TextEditingController(text: driver?.pin.isNotEmpty == true ? driver!.pin : '123456');
    String selectedLicenseClass = driver?.licenseClass ?? 'Class C - Heavy Goods (Rigid)';
    String? selectedTruckId = driver?.assignedTruckId;

    final licenseClasses = [
      'Class C - Heavy Goods (Rigid)',
      'Class D - Heavy Articulated (Trailer)',
      'Class B - Light Goods / Van',
      'Class E - Special Equipment / Hauler',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.9,
            ),
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle
                  Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Iconsax.user_add, color: AvailColors.primary, size: 24),
                        const SizedBox(width: 10),
                        Text(
                          isEditing ? 'Edit Driver Details' : 'Add Driver to Roster',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Form Fields
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Full Name
                          TextFormField(
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Driver Full Name *',
                              hintText: 'e.g. Kwame Mensah',
                              prefixIcon: Icon(Iconsax.user),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter driver full name' : null,
                          ),
                          const SizedBox(height: 14),

                          // Phone Number
                          TextFormField(
                            controller: phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone Number *',
                              hintText: 'e.g. 0241234567 or +233...',
                              prefixIcon: Icon(Iconsax.call),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter phone number' : null,
                          ),
                          const SizedBox(height: 14),

                          // Driver App PIN (4-6 digits)
                          TextFormField(
                            controller: pinCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'Driver App Login PIN *',
                              hintText: 'e.g. 123456',
                              helperText: 'Driver will use this PIN + their phone to log into the driver app',
                              prefixIcon: Icon(Iconsax.key),
                              counterText: '',
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Please set a 4-6 digit PIN for this driver';
                              if (v.trim().length < 4 || v.trim().length > 6) return 'PIN must be 4 to 6 digits';
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),

                          // Commercial License Number
                          TextFormField(
                            controller: licenseCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Commercial Driving License No. *',
                              hintText: 'e.g. DL-9832049',
                              prefixIcon: Icon(Iconsax.card),
                            ),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Please enter license number' : null,
                          ),
                          const SizedBox(height: 14),

                          // License Class Dropdown
                          DropdownButtonFormField<String>(
                            value: selectedLicenseClass,
                            decoration: const InputDecoration(
                              labelText: 'Driver License Class *',
                              prefixIcon: Icon(Iconsax.security_user),
                            ),
                            items: licenseClasses
                                .map((cls) => DropdownMenuItem(
                                      value: cls,
                                      child: Text(cls, style: const TextStyle(fontSize: 13)),
                                    ))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setModalState(() => selectedLicenseClass = val);
                            },
                          ),
                          const SizedBox(height: 14),

                          // Assign Dedicated Truck Dropdown
                          Obx(() {
                            final trucks = fleetCtrl.trucks;
                            return DropdownButtonFormField<String?>(
                              value: selectedTruckId,
                              decoration: const InputDecoration(
                                labelText: 'Dedicated Assigned Truck (Optional)',
                                hintText: 'Pair a dedicated truck to this driver',
                                prefixIcon: Icon(Iconsax.truck),
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('None (Pool Driver - Floating)', style: TextStyle(color: Colors.grey, fontSize: 13)),
                                ),
                                ...trucks.map((t) {
                                  final isDedicatedToOther = t.assignedDriverId != null &&
                                      t.assignedDriverId!.isNotEmpty &&
                                      t.assignedDriverId != driver?.id;
                                  final isDedicatedToThis = (t.id == selectedTruckId || (driver != null && t.assignedDriverId == driver.id));

                                  return DropdownMenuItem<String?>(
                                    value: t.id,
                                    enabled: !isDedicatedToOther,
                                    child: Text(
                                      isDedicatedToOther
                                          ? '${t.truckName} 🔒 (Paired to ${t.assignedDriverName ?? "another driver"})'
                                          : '${t.truckName} (${t.licensePlate})${isDedicatedToThis ? " ✓ Currently Paired" : ""}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isDedicatedToOther ? Colors.grey : null,
                                      ),
                                    ),
                                  );
                                }),
                              ],
                              onChanged: (val) {
                                setModalState(() => selectedTruckId = val);
                              },
                            );
                          }),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Action Buttons
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: () async {
                              if (!formKey.currentState!.validate()) return;

                              final name = nameCtrl.text.trim();
                              final phone = phoneCtrl.text.trim();
                              final lic = licenseCtrl.text.trim().toUpperCase();
                              final pin = pinCtrl.text.trim();

                              FleetTruckModel? assignedTrk;
                              if (selectedTruckId != null) {
                                assignedTrk = fleetCtrl.trucks.firstWhereOrNull((t) => t.id == selectedTruckId);
                              }

                              bool success;
                              if (isEditing) {
                                driver.fullName = name;
                                driver.phoneNumber = phone;
                                driver.licenseNumber = lic;
                                driver.licenseClass = selectedLicenseClass;
                                driver.pin = pin;
                                driver.assignedTruckId = selectedTruckId;
                                driver.assignedTruckPlate = assignedTrk?.licensePlate;
                                success = await fleetCtrl.updateDriver(driver, previousTruckId: previousTruckId);
                              } else {
                                success = await fleetCtrl.addDriver(
                                  fullName: name,
                                  phoneNumber: phone,
                                  licenseNumber: lic,
                                  licenseClass: selectedLicenseClass,
                                  pin: pin,
                                  assignedTruckId: selectedTruckId,
                                  assignedTruckPlate: assignedTrk?.licensePlate,
                                );
                              }

                              if (success && ctx.mounted) {
                                Navigator.pop(ctx);
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AvailColors.primary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: Text(
                              isEditing ? 'Save Changes' : 'Add Driver to Roster',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // HELPER WIDGETS
  // ===========================================================================

  Widget _buildStatCard({
    required String title,
    required String count,
    required Color color,
    required IconData icon,
    required bool isDark,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 4),
            Text(
              count,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(IconData icon, String label, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (color ?? Colors.grey).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color ?? Colors.grey.shade700),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color ?? Colors.grey.shade800),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateWidget({
    required IconData icon,
    required String title,
    required String description,
    required String buttonText,
    required VoidCallback onPressed,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AvailColors.primary.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AvailColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.4),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.add, color: Colors.black),
              label: Text(buttonText, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AvailColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete({
    required String title,
    required String message,
    required VoidCallback onConfirm,
  }) {
    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Iconsax.warning_2, color: Colors.red, size: 22),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Get.back();
              onConfirm();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmUnassign({
    required String title,
    required String message,
    required VoidCallback onConfirm,
  }) {
    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.link_off, color: Colors.orange, size: 22),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Text(message, style: const TextStyle(fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Get.back(),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Get.back();
              onConfirm();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Unassign', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  String _formatTruckType(String type) {
    switch (type.toLowerCase()) {
      case 'flatbed':
        return 'Flatbed';
      case 'container':
        return 'Container Carrier';
      case 'box_truck':
        return 'Box Truck';
      case 'tipper':
        return 'Tipper';
      case 'tanker':
        return 'Tanker';
      case 'heavy_rigid':
        return 'Heavy Rigid';
      case 'van':
        return 'Cargo Van';
      default:
        return type.toUpperCase();
    }
  }
}
