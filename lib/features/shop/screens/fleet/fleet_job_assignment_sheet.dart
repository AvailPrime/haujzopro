import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:iconsax/iconsax.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../commons/widgets/loader/loaders.dart';
import '../../../../data/repositories/authentication/authentication_repository.dart';
import '../../../../data/repositories/bookings/booking_repository.dart';
import '../../../../utils/constants/colors.dart';
import '../../../../utils/formatters/formatter.dart';
import '../../controllers/active_jobs_controller.dart';
import '../../controllers/driver/driver_dashboard_controller.dart';
import '../../controllers/fleet/fleet_controller.dart';
import '../../models/booking_model.dart';
import '../../models/fleet_driver_model.dart';
import '../../models/fleet_truck_model.dart';
import 'fleet_management_screen.dart';

class FleetJobAssignmentSheet extends StatefulWidget {
  final BookingModel booking;
  final bool isReassignment;

  const FleetJobAssignmentSheet({
    super.key,
    required this.booking,
    this.isReassignment = false,
  });

  static Future<void> show(
    BuildContext context,
    BookingModel booking, {
    bool isReassignment = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FleetJobAssignmentSheet(
        booking: booking,
        isReassignment: isReassignment,
      ),
    );
  }

  @override
  State<FleetJobAssignmentSheet> createState() => _FleetJobAssignmentSheetState();
}

class _FleetJobAssignmentSheetState extends State<FleetJobAssignmentSheet> {
  String? selectedTruckId;
  String? selectedDriverId;
  bool isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final fleetCtrl = FleetController.instance;

    // Search for the best initial truck + driver pair:
    // First, look for an available dedicated truck whose dedicated driver is also available
    for (final truck in fleetCtrl.trucks) {
      if (!truck.isAvailable) continue;
      if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty) {
        final drv = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == truck.assignedDriverId);
        if (drv != null && drv.isAvailable) {
          selectedTruckId = truck.id;
          selectedDriverId = drv.id;
          break;
        }
      }
    }

    // If no ready dedicated pair found, look for an available pool truck and an available pool driver
    if (selectedTruckId == null) {
      final poolTruck = fleetCtrl.trucks.firstWhereOrNull((t) => t.isAvailable && (t.assignedDriverId == null || t.assignedDriverId!.isEmpty));
      if (poolTruck != null) {
        selectedTruckId = poolTruck.id;
        final poolDriver = fleetCtrl.availableUnassignedDrivers.firstOrNull;
        if (poolDriver != null) {
          selectedDriverId = poolDriver.id;
        }
      }
    }

    // Fallback: first available truck if any
    if (selectedTruckId == null && fleetCtrl.availableTrucks.isNotEmpty) {
      selectedTruckId = fleetCtrl.availableTrucks.first.id;
      final truck = fleetCtrl.availableTrucks.first;
      if (truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty) {
        selectedDriverId = truck.assignedDriverId;
      } else if (fleetCtrl.availableUnassignedDrivers.isNotEmpty) {
        selectedDriverId = fleetCtrl.availableUnassignedDrivers.first.id;
      }
    }
  }

  Future<void> _dispatchJob() async {
    final fleetCtrl = FleetController.instance;
    final authRepo = Get.find<AuthenticationRepository>();
    final bookingRepo = Get.find<BookingRepository>();

    if (selectedTruckId == null || selectedTruckId!.isEmpty) {
      HapticFeedback.vibrate();
      AvailLoaders.warningSnackBar(
        title: 'Select Truck',
        message: 'Please choose a truck from your fleet to assign to this shipment.',
      );
      return;
    }

    final selectedTruck = fleetCtrl.trucks.firstWhereOrNull((t) => t.id == selectedTruckId);
    if (selectedTruck == null) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Selected truck is invalid.');
      return;
    }

    if (!selectedTruck.isAvailable) {
      AvailLoaders.warningSnackBar(
        title: 'Truck Unavailable',
        message: '${selectedTruck.truckName} (${selectedTruck.licensePlate}) is currently ${selectedTruck.status.toUpperCase()}.',
      );
      return;
    }

    // Dedicated pairing enforcement rules
    final isDedicatedTruck = selectedTruck.assignedDriverId != null && selectedTruck.assignedDriverId!.isNotEmpty;

    if (isDedicatedTruck) {
      // Must be assigned to its dedicated driver
      if (selectedDriverId != selectedTruck.assignedDriverId) {
        AvailLoaders.errorSnackBar(
          title: 'Dedicated Vehicle Locked',
          message: 'Truck ${selectedTruck.licensePlate} is dedicated to ${selectedTruck.assignedDriverName}. To assign another driver, unassign them in Fleet Hub first.',
        );
        return;
      }
      final dedicatedDrv = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedTruck.assignedDriverId);
      if (dedicatedDrv == null || !dedicatedDrv.isAvailable) {
        AvailLoaders.warningSnackBar(
          title: 'Dedicated Driver Unavailable',
          message: '${selectedTruck.assignedDriverName ?? "Dedicated driver"} is currently ${dedicatedDrv?.status.toUpperCase() ?? "unavailable"}. Unassign the vehicle in Fleet Hub to dispatch it with another driver.',
        );
        return;
      }
    } else {
      // Pool truck: driver must be selected and must NOT be dedicated to another truck
      if (selectedDriverId == null || selectedDriverId!.isEmpty) {
        HapticFeedback.vibrate();
        AvailLoaders.warningSnackBar(
          title: 'Select Driver',
          message: 'Please choose an unassigned fleet driver for this pool truck.',
        );
        return;
      }
      final poolDrv = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);
      if (poolDrv == null) {
        AvailLoaders.errorSnackBar(title: 'Error', message: 'Selected driver was not found.');
        return;
      }
      if (poolDrv.assignedTruckId != null && poolDrv.assignedTruckId!.isNotEmpty) {
        AvailLoaders.errorSnackBar(
          title: 'Driver Dedicated to Another Vehicle',
          message: '${poolDrv.fullName} is dedicated to truck ${poolDrv.assignedTruckPlate}. They cannot be assigned to another vehicle unless unassigned in Fleet Hub first.',
        );
        return;
      }
      if (!poolDrv.isAvailable) {
        AvailLoaders.warningSnackBar(
          title: 'Driver Unavailable',
          message: '${poolDrv.fullName} is currently ${poolDrv.status.toUpperCase()}.',
        );
        return;
      }
    }

    FleetDriverModel? selectedDriver;
    if (selectedDriverId != null && selectedDriverId!.isNotEmpty) {
      selectedDriver = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);
    }

    final companyId = authRepo.authUser?.uid;
    if (companyId == null) {
      AvailLoaders.errorSnackBar(title: 'Error', message: 'Not authenticated.');
      return;
    }

    final driver = await authRepo.fetchDriverDetails();

    setState(() => isSubmitting = true);
    HapticFeedback.heavyImpact();

    try {
      final String driverName = selectedDriver?.fullName.isNotEmpty == true
          ? selectedDriver!.fullName
          : (selectedTruck.assignedDriverName?.isNotEmpty == true
              ? selectedTruck.assignedDriverName!
              : (driver?.fullName ?? 'Fleet Driver'));

      final String driverPhone = selectedDriver?.phoneNumber.isNotEmpty == true
          ? selectedDriver!.phoneNumber
          : (selectedTruck.assignedDriverPhone?.isNotEmpty == true
              ? selectedTruck.assignedDriverPhone!
              : (driver?.phoneNumber ?? ''));

      final String driverPhoto = selectedDriver?.profilePicture.trim().isNotEmpty == true
          ? selectedDriver!.profilePicture.trim()
          : (driver?.profilePicture ?? '').trim();

      if (widget.isReassignment) {
        await bookingRepo.reassignFleetBooking(
          booking: widget.booking,
          companyId: companyId,
          newTruckId: selectedTruck.id,
          newDriverName: driverName,
          newDriverPhone: driverPhone,
          newVehiclePlate: selectedTruck.licensePlate,
          newVehicleModel:
              selectedTruck.truckModel.isNotEmpty ? selectedTruck.truckModel : selectedTruck.truckName,
          newTruckType: selectedTruck.truckType,
          newAssignedDriverId: selectedDriver?.id,
          newDriverRating: selectedDriver?.rating ?? 5.0,
          newDriverImage: driverPhoto,
        );
      } else {
        await bookingRepo.acceptBooking(
          widget.booking,
          companyId,
          driverName,
          driverPhone,
          selectedTruck.licensePlate,
          selectedTruck.truckModel.isNotEmpty ? selectedTruck.truckModel : selectedTruck.truckName,
          companyId: companyId,
          companyName: driver?.companyName.isNotEmpty == true ? driver!.companyName : 'Fleet Operator',
          assignedTruckId: selectedTruck.id,
          assignedDriverId: selectedDriver?.id,
          truckType: selectedTruck.truckType,
          rating: selectedDriver?.rating ?? 5.0,
          driverImage: driverPhoto,
        );
      }

      // Trigger ActiveJobs reload
      if (Get.isRegistered<ActiveJobsController>()) {
        Get.find<ActiveJobsController>().fetchActiveJobs();
      }

      // Trigger Dashboard reload
      if (Get.isRegistered<DriverDashboardController>()) {
        final dash = DriverDashboardController.instance;
        if (!widget.isReassignment) {
          dash.selectedBooking.value = widget.booking;
          dash.fetchAvailableBookings();
        }
        dash.fetchActiveTasks();
      }

      if (mounted) {
        Navigator.of(context).pop();
      }

      AvailLoaders.successSnackBar(
        title: widget.isReassignment ? 'Shipment Reassigned! 🚚' : 'Shipment Dispatched! 🚚',
        message: widget.isReassignment
            ? 'Reassigned to ${selectedTruck.licensePlate} ($driverName). Previous truck & driver released.'
            : 'Assigned to ${selectedTruck.licensePlate} ($driverName). Task added to your Fleet Tasks.',
      );
    } catch (e) {
      if (mounted) {
        setState(() => isSubmitting = false);
      }
      AvailLoaders.errorSnackBar(title: 'Dispatch Failed', message: e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final fleetCtrl = FleetController.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AvailColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isReassignment ? 'Reassign Truck & Driver' : 'Dispatch to Fleet',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      Text(
                        widget.isReassignment
                            ? 'Swap to another on-duty truck & driver; previous crew will be released'
                            : 'Select truck and assigned driver for this shipment',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Scrollable Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. SHIPMENT SUMMARY CARD
                  _buildShipmentSummaryCard(isDark),
                  const SizedBox(height: 20),

                  // 2. CHOOSE TRUCK SECTION (SMART DROPDOWN)
                  Obx(() {
                    if (fleetCtrl.trucks.isEmpty) {
                      return _buildEmptyState(
                        icon: Iconsax.truck,
                        title: 'No Trucks in Fleet',
                        subtitle: 'Register your company trucks to start assigning shipments.',
                        buttonLabel: 'Add Truck Now',
                        onTap: () {
                          Navigator.of(context).pop();
                          Get.to(() => const FleetManagementScreen(initialTabIndex: 0));
                        },
                      );
                    }
                    return _buildTruckDropdown(isDark);
                  }),
                  const SizedBox(height: 16),

                  // 3. CHOOSE DRIVER SECTION (SMART DROPDOWN OR LOCKED DEDICATED CARD)
                  Obx(() {
                    if (fleetCtrl.drivers.isEmpty) {
                      return _buildEmptyState(
                        icon: Iconsax.user,
                        title: 'No Company Drivers Added',
                        subtitle: 'Add drivers to your roster to dispatch jobs.',
                        buttonLabel: 'Add Driver to Roster',
                        onTap: () {
                          Navigator.of(context).pop();
                          Get.to(() => const FleetManagementScreen(initialTabIndex: 1));
                        },
                      );
                    }
                    return _buildDriverSection(isDark);
                  }),

                  // 4. DISPATCH CONFIRMATION PREVIEW CARD
                  Obx(() {
                    final selectedTruck = fleetCtrl.trucks.firstWhereOrNull((t) => t.id == selectedTruckId);
                    final selectedDriver = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);

                    if (selectedTruck == null) return const SizedBox.shrink();

                    return Column(
                      children: [
                        const SizedBox(height: 16),
                        _buildDispatchPreviewCard(selectedTruck, selectedDriver, isDark),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),

          // Action Buttons
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: bgColor,
              border: Border(top: BorderSide(color: isDark ? Colors.grey.shade800 : Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: isSubmitting ? null : () => Navigator.of(context).pop(),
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
                    onPressed: isSubmitting ? null : _dispatchJob,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AvailColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: isSubmitting
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                        : Text(
                            widget.isReassignment ? 'Confirm Reassignment 🚚' : 'Dispatch Shipment 🚚',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // SMART DROPDOWNS & DISPATCH PREVIEW
  // ===========================================================================

  // ===========================================================================
  // SEARCHABLE DYNAMIC SELECTORS & PICKERS
  // ===========================================================================

  Widget _buildTruckDropdown(bool isDark) {
    final fleetCtrl = FleetController.instance;
    final selectedTruck = fleetCtrl.trucks.firstWhereOrNull((t) => t.id == selectedTruckId);

    final isDedicated = selectedTruck != null &&
        selectedTruck.assignedDriverId != null &&
        selectedTruck.assignedDriverId!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '1. Select Fleet Truck',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                Get.to(() => const FleetManagementScreen(initialTabIndex: 0));
              },
              icon: const Icon(Icons.add, size: 14, color: AvailColors.primary),
              label: const Text('Add Truck', style: TextStyle(fontSize: 11, color: AvailColors.primary)),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Interactive Searchable Selector Tile
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openSearchableTruckPicker(context, isDark),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selectedTruck != null
                      ? AvailColors.primary.withValues(alpha: 0.6)
                      : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                  width: selectedTruck != null ? 1.5 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AvailColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: selectedTruck != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      '${selectedTruck.licensePlate} • ${selectedTruck.truckName}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  _buildStatusBadge(selectedTruck.status),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${selectedTruck.truckType.toUpperCase()} • Capacity: ${selectedTruck.capacity}',
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(
                                    isDedicated ? Icons.lock : Icons.link,
                                    size: 11,
                                    color: isDedicated ? Colors.blue : Colors.teal,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      isDedicated
                                          ? 'Dedicated: ${selectedTruck.assignedDriverName ?? "Driver"} (Auto-locked)'
                                          : 'Floating Pool Truck',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: isDedicated ? Colors.blue : Colors.teal,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Select Fleet Truck',
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tap to search by plate, model, capacity...',
                                style: TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Iconsax.search_normal_1, size: 12, color: AvailColors.primary),
                        const SizedBox(width: 4),
                        Text(
                          selectedTruck != null ? 'Change' : 'Search',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AvailColors.primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openSearchableTruckPicker(BuildContext context, bool isDark) async {
    final fleetCtrl = FleetController.instance;
    final searchController = TextEditingController();
    String activeFilter = 'All'; // 'All', 'Available', 'Dedicated', 'Pool'

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = searchController.text.trim().toLowerCase();

            final allTrucks = fleetCtrl.trucks;
            final availableCount = allTrucks.where((t) => t.isAvailable).length;
            final dedicatedCount = allTrucks.where((t) => t.assignedDriverId != null && t.assignedDriverId!.isNotEmpty).length;
            final poolCount = allTrucks.where((t) => t.assignedDriverId == null || t.assignedDriverId!.isEmpty).length;

            final filteredList = allTrucks.where((truck) {
              final isDedicated = truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty;

              // Filter chip
              if (activeFilter == 'Available' && !truck.isAvailable) return false;
              if (activeFilter == 'Dedicated' && !isDedicated) return false;
              if (activeFilter == 'Pool' && isDedicated) return false;

              // Text search query
              if (query.isEmpty) return true;
              final matchesPlate = truck.licensePlate.toLowerCase().contains(query);
              final matchesName = truck.truckName.toLowerCase().contains(query);
              final matchesModel = truck.truckModel.toLowerCase().contains(query);
              final matchesType = truck.truckType.toLowerCase().contains(query);
              final matchesCap = truck.capacity.toLowerCase().contains(query);
              final matchesDriver = (truck.assignedDriverName ?? '').toLowerCase().contains(query);

              return matchesPlate || matchesName || matchesModel || matchesType || matchesCap || matchesDriver;
            }).toList();

            final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Iconsax.truck_fast, color: AvailColors.primary, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Select Fleet Truck',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              Text(
                                '${filteredList.length} of ${allTrucks.length} trucks shown',
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(modalCtx).pop(),
                        ),
                      ],
                    ),
                  ),

                  // Search Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: TextField(
                      controller: searchController,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search plate, model, capacity, driver...',
                        hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                        prefixIcon: const Icon(Iconsax.search_normal_1, size: 18, color: AvailColors.primary),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  searchController.clear();
                                  setModalState(() {});
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),

                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Row(
                      children: [
                        _buildFilterChip('All', 'All (${allTrucks.length})', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Available', 'Available ($availableCount)', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Dedicated', 'Dedicated ($dedicatedCount)', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Pool', 'Pool ($poolCount)', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Truck List
                  Expanded(
                    child: filteredList.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Iconsax.search_status, size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    query.isNotEmpty
                                        ? 'No trucks matching "$query"'
                                        : 'No trucks match this filter',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Try adjusting your search keywords or filter tab.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: filteredList.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, index) {
                              final truck = filteredList[index];
                              final isSelected = truck.id == selectedTruckId;
                              final isDedicated = truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty;

                              FleetDriverModel? dedicatedDriver;
                              if (isDedicated) {
                                dedicatedDriver = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == truck.assignedDriverId);
                              }
                              final isDedicatedDriverAvailable = !isDedicated || (dedicatedDriver != null && dedicatedDriver.isAvailable);
                              final isSelectable = truck.isAvailable && isDedicatedDriverAvailable;

                              return InkWell(
                                onTap: () {
                                  if (!isSelectable) {
                                    HapticFeedback.vibrate();
                                    if (!truck.isAvailable) {
                                      AvailLoaders.warningSnackBar(
                                        title: 'Truck Unavailable',
                                        message: '${truck.truckName} is currently ${truck.status.toUpperCase()}.',
                                      );
                                    } else {
                                      AvailLoaders.warningSnackBar(
                                        title: 'Dedicated Driver Unavailable',
                                        message: 'Dedicated driver ${truck.assignedDriverName ?? ""} is ${dedicatedDriver?.status.toUpperCase() ?? "unavailable"}.',
                                      );
                                    }
                                    return;
                                  }

                                  setState(() {
                                    selectedTruckId = truck.id;
                                    if (isDedicated) {
                                      selectedDriverId = truck.assignedDriverId;
                                    } else {
                                      // If currently selected driver is dedicated to another vehicle, reset to pool
                                      final curr = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);
                                      if (curr != null && curr.assignedTruckId != null && curr.assignedTruckId!.isNotEmpty) {
                                        selectedDriverId = fleetCtrl.availableUnassignedDrivers.firstOrNull?.id;
                                      }
                                    }
                                  });
                                  Navigator.of(modalCtx).pop();
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AvailColors.primary.withValues(alpha: 0.1)
                                        : (isDark ? const Color(0xFF0F172A) : Colors.grey.shade50),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? AvailColors.primary
                                          : (isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                                      width: isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: isSelectable
                                              ? AvailColors.primary.withValues(alpha: 0.15)
                                              : Colors.grey.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Icon(
                                          Iconsax.truck,
                                          color: isSelectable ? AvailColors.primary : Colors.grey,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    '${truck.licensePlate} • ${truck.truckName}',
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 13,
                                                      color: isSelectable ? null : Colors.grey,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                _buildStatusBadge(truck.status),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${truck.truckType.toUpperCase()} • Capacity: ${truck.capacity}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isSelectable ? Colors.grey.shade600 : Colors.grey.shade500,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Icon(
                                                  isDedicated ? Icons.lock : Icons.link,
                                                  size: 11,
                                                  color: isDedicated ? Colors.blue : Colors.teal,
                                                ),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    isDedicated
                                                        ? 'Dedicated: ${truck.assignedDriverName ?? "Driver"} (${dedicatedDriver?.status ?? "Available"})'
                                                        : 'Pool Truck (Floating assignment)',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: isDedicated ? Colors.blue : Colors.teal,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (isSelected)
                                        const CircleAvatar(
                                          radius: 12,
                                          backgroundColor: AvailColors.primary,
                                          child: Icon(Icons.check, size: 14, color: Colors.black),
                                        )
                                      else if (!isSelectable)
                                        const Icon(Icons.block, size: 16, color: Colors.grey)
                                      else
                                        const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                                    ],
                                  ),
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
      },
    );
  }

  Widget _buildDriverSection(bool isDark) {
    final fleetCtrl = FleetController.instance;

    final selectedTruck = fleetCtrl.trucks.firstWhereOrNull((t) => t.id == selectedTruckId);
    final isTruckDedicated = selectedTruck != null &&
        selectedTruck.assignedDriverId != null &&
        selectedTruck.assignedDriverId!.isNotEmpty;

    final selectedDriver = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedDriverId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              '2. Assign Fleet Driver',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                Get.to(() => const FleetManagementScreen(initialTabIndex: 1));
              },
              icon: const Icon(Icons.add, size: 14, color: AvailColors.primary),
              label: const Text('Add Driver', style: TextStyle(fontSize: 11, color: AvailColors.primary)),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
            ),
          ],
        ),
        const SizedBox(height: 6),

        if (isTruckDedicated) ...[
          // Dedicated Pair Locked Card
          Builder(builder: (ctx) {
            final dedicatedDriver = fleetCtrl.drivers.firstWhereOrNull((d) => d.id == selectedTruck.assignedDriverId);

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.35), width: 1.5),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.lock, color: Colors.blue, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                dedicatedDriver?.fullName ?? selectedTruck.assignedDriverName ?? 'Dedicated Driver',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('LOCKED PAIR',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.blue)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          dedicatedDriver != null
                              ? '${dedicatedDriver.phoneNumber} • ${dedicatedDriver.licenseClass}'
                              : (selectedTruck.assignedDriverPhone ?? 'Dedicated driver paired to vehicle'),
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Paired to this vehicle. To assign another driver, unassign in Fleet Hub first.',
                          style: TextStyle(fontSize: 10, color: Colors.blue),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildDriverStatusBadge(dedicatedDriver?.status ?? 'available'),
                ],
              ),
            );
          }),
        ] else ...[
          // Floating Pool Driver Searchable Selector Tile
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openSearchableDriverPicker(context, isDark),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selectedDriver != null
                        ? AvailColors.primary.withValues(alpha: 0.6)
                        : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
                    width: selectedDriver != null ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AvailColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Iconsax.user, color: AvailColors.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: selectedDriver != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        selectedDriver.fullName,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    _buildDriverStatusBadge(selectedDriver.status),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${selectedDriver.phoneNumber} • ${selectedDriver.licenseClass}',
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.link, size: 11, color: Colors.teal),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Floating Pool Driver • ⭐ ${selectedDriver.rating.toStringAsFixed(1)}',
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.teal,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            )
                          : const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Choose Available Pool Driver',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Tap to search by name, phone, license class...',
                                  style: TextStyle(fontSize: 11, color: Colors.grey),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Iconsax.search_normal_1, size: 12, color: AvailColors.primary),
                          const SizedBox(width: 4),
                          Text(
                            selectedDriver != null ? 'Change' : 'Search',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AvailColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _openSearchableDriverPicker(BuildContext context, bool isDark) async {
    final fleetCtrl = FleetController.instance;
    final searchController = TextEditingController();
    String activeFilter = 'All'; // 'All', 'Available', 'Pool Only'

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final query = searchController.text.trim().toLowerCase();

            final allDrivers = fleetCtrl.drivers;
            final availableCount = allDrivers.where((d) => d.isAvailable).length;
            final poolCount = allDrivers.where((d) => d.assignedTruckId == null || d.assignedTruckId!.isEmpty).length;

            final filteredList = allDrivers.where((driver) {
              final isDedicated = driver.assignedTruckId != null && driver.assignedTruckId!.isNotEmpty;

              // Filter chip
              if (activeFilter == 'Available' && !driver.isAvailable) return false;
              if (activeFilter == 'Pool Only' && isDedicated) return false;

              // Text search query
              if (query.isEmpty) return true;
              final matchesName = driver.fullName.toLowerCase().contains(query);
              final matchesPhone = driver.phoneNumber.toLowerCase().contains(query);
              final matchesLicense = driver.licenseClass.toLowerCase().contains(query);
              final matchesPlate = (driver.assignedTruckPlate ?? '').toLowerCase().contains(query);

              return matchesName || matchesPhone || matchesLicense || matchesPlate;
            }).toList();

            final sheetBg = isDark ? const Color(0xFF1E293B) : Colors.white;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.85,
              ),
              decoration: BoxDecoration(
                color: sheetBg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Handle
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AvailColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Iconsax.user, color: AvailColors.primary, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Assign Fleet Driver',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              Text(
                                '${filteredList.length} of ${allDrivers.length} drivers shown',
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(modalCtx).pop(),
                        ),
                      ],
                    ),
                  ),

                  // Search Bar
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: TextField(
                      controller: searchController,
                      onChanged: (_) => setModalState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search driver name, phone, license class...',
                        hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                        prefixIcon: const Icon(Iconsax.search_normal_1, size: 18, color: AvailColors.primary),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  searchController.clear();
                                  setModalState(() {});
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F172A) : Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),

                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Row(
                      children: [
                        _buildFilterChip('All', 'All (${allDrivers.length})', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Available', 'Available ($availableCount)', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                        const SizedBox(width: 8),
                        _buildFilterChip('Pool Only', 'Pool Drivers ($poolCount)', activeFilter, (val) {
                          setModalState(() => activeFilter = val);
                        }, isDark),
                      ],
                    ),
                  ),
                  const Divider(height: 1),

                  // Driver List
                  Expanded(
                    child: filteredList.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Iconsax.search_status, size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    query.isNotEmpty
                                        ? 'No drivers matching "$query"'
                                        : 'No drivers match this filter',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Try adjusting your search keywords or filter tab.',
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: filteredList.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (ctx, index) {
                              final drv = filteredList[index];
                              final isSelected = drv.id == selectedDriverId;
                              final isDedicated = drv.assignedTruckId != null && drv.assignedTruckId!.isNotEmpty;
                              final isSelectable = !isDedicated && drv.isAvailable;

                              return InkWell(
                                onTap: () {
                                  if (!isSelectable) {
                                    HapticFeedback.vibrate();
                                    if (isDedicated) {
                                      AvailLoaders.errorSnackBar(
                                        title: 'Driver Dedicated to Another Vehicle',
                                        message: '${drv.fullName} is dedicated to truck ${drv.assignedTruckPlate}. They cannot be assigned to another vehicle unless unassigned in Fleet Hub first.',
                                      );
                                    } else {
                                      AvailLoaders.warningSnackBar(
                                        title: 'Driver Unavailable',
                                        message: '${drv.fullName} is currently ${drv.status.toUpperCase()}.',
                                      );
                                    }
                                    return;
                                  }

                                  setState(() => selectedDriverId = drv.id);
                                  Navigator.of(modalCtx).pop();
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AvailColors.primary.withValues(alpha: 0.1)
                                        : (isDark ? const Color(0xFF0F172A) : Colors.grey.shade50),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? AvailColors.primary
                                          : (isDark ? const Color(0xFF334155) : Colors.grey.shade200),
                                      width: isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: isSelectable
                                            ? AvailColors.primary.withValues(alpha: 0.15)
                                            : Colors.grey.withValues(alpha: 0.15),
                                        backgroundImage: (drv.profilePicture.trim().isNotEmpty &&
                                                drv.profilePicture.trim().startsWith('http'))
                                            ? CachedNetworkImageProvider(drv.profilePicture.trim())
                                            : null,
                                        child: (drv.profilePicture.trim().isNotEmpty &&
                                                drv.profilePicture.trim().startsWith('http'))
                                            ? null
                                            : Text(
                                                drv.fullName.isNotEmpty ? drv.fullName[0].toUpperCase() : 'D',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: isSelectable ? AvailColors.primary : Colors.grey,
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    drv.fullName,
                                                    style: TextStyle(
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 13,
                                                      color: isSelectable ? null : Colors.grey,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                _buildDriverStatusBadge(drv.status),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${drv.phoneNumber} • Class ${drv.licenseClass} • ⭐ ${drv.rating.toStringAsFixed(1)}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isSelectable ? Colors.grey.shade600 : Colors.grey.shade500,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Icon(
                                                  isDedicated ? Icons.lock : Icons.link,
                                                  size: 11,
                                                  color: isDedicated ? Colors.blue : Colors.teal,
                                                ),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text(
                                                    isDedicated
                                                        ? 'Dedicated to ${drv.assignedTruckPlate} (Locked)'
                                                        : 'Floating Pool Driver',
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: isDedicated ? Colors.blue : Colors.teal,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (isSelected)
                                        const CircleAvatar(
                                          radius: 12,
                                          backgroundColor: AvailColors.primary,
                                          child: Icon(Icons.check, size: 14, color: Colors.black),
                                        )
                                      else if (!isSelectable)
                                        const Icon(Icons.block, size: 16, color: Colors.grey)
                                      else
                                        const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
                                    ],
                                  ),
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
      },
    );
  }

  Widget _buildFilterChip(
    String filterKey,
    String label,
    String activeFilter,
    ValueChanged<String> onSelect,
    bool isDark,
  ) {
    final isActive = activeFilter == filterKey;
    return GestureDetector(
      onTap: () => onSelect(filterKey),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? AvailColors.primary
              : (isDark ? const Color(0xFF0F172A) : Colors.grey.shade100),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? AvailColors.primary
                : (isDark ? const Color(0xFF334155) : Colors.grey.shade300),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            color: isActive ? Colors.black : (isDark ? Colors.grey.shade300 : Colors.grey.shade700),
          ),
        ),
      ),
    );
  }

  Widget _buildDispatchPreviewCard(
    FleetTruckModel truck,
    FleetDriverModel? driver,
    bool isDark,
  ) {
    final isDedicated = truck.assignedDriverId != null && truck.assignedDriverId!.isNotEmpty;
    final driverName = driver?.fullName ?? truck.assignedDriverName ?? 'Fleet Driver';
    final driverPhone = driver?.phoneNumber ?? truck.assignedDriverPhone ?? 'N/A';
    final isReady = truck.isAvailable && (driver?.isAvailable ?? true);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isReady
              ? (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
              : Colors.orange.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isReady ? Iconsax.verify5 : Iconsax.warning_2,
                color: isReady ? const Color(0xFF10B981) : Colors.orange,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'Dispatch Assignment Preview',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: isReady ? null : Colors.orange,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isReady ? const Color(0xFF10B981) : Colors.orange).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isReady ? 'READY TO DISPATCH' : 'CHECK AVAILABILITY',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isReady ? const Color(0xFF10B981) : Colors.orange,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // Vehicle info
          Row(
            children: [
              const Icon(Iconsax.truck, size: 14, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${truck.licensePlate} • ${truck.truckName} (${truck.capacity})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Driver info
          Row(
            children: [
              const Icon(Iconsax.user, size: 14, color: Colors.grey),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$driverName ($driverPhone)',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Assignment type
          Row(
            children: [
              Icon(
                isDedicated ? Icons.lock : Icons.link,
                size: 14,
                color: isDedicated ? Colors.blue : Colors.teal,
              ),
              const SizedBox(width: 8),
              Text(
                isDedicated ? 'Dedicated Vehicle-Driver Allocation' : 'Floating Pool Resource Allocation',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDedicated ? Colors.blue : Colors.teal,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShipmentSummaryCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Job #${widget.booking.bookingId.isNotEmpty ? widget.booking.bookingId : widget.booking.id}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.grey),
              ),
              Text(
                AvailFormatter.formatCurrency(widget.booking.price),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF10B981)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Route
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  const Icon(Icons.circle, color: Color(0xFF10B981), size: 10),
                  Container(height: 20, width: 2, color: Colors.grey.shade400),
                  const Icon(Icons.location_on, color: Color(0xFFEF4444), size: 12),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.booking.pickupAddress.isNotEmpty ? widget.booking.pickupAddress : 'Pickup Location',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      widget.booking.dropoffAddress.isNotEmpty ? widget.booking.dropoffAddress : 'Dropoff Location',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildTag(Iconsax.box, widget.booking.cargoType),
              const SizedBox(width: 8),
              if (widget.booking.weight > 0) ...[
                _buildTag(Iconsax.weight, '${widget.booking.weight} Tons'),
                const SizedBox(width: 8),
              ],
              if (widget.booking.distance > 0)
                _buildTag(Iconsax.routing, '${widget.booking.distance.toStringAsFixed(1)} km'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTag(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: Colors.grey.shade600),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color bg;
    Color fg;
    String label;

    switch (status.toLowerCase()) {
      case 'available':
        bg = const Color(0xFF10B981).withValues(alpha: 0.15);
        fg = const Color(0xFF10B981);
        label = 'Available';
        break;
      case 'on_trip':
        bg = Colors.blue.withValues(alpha: 0.15);
        fg = Colors.blue;
        label = 'On Trip';
        break;
      case 'maintenance':
        bg = Colors.orange.withValues(alpha: 0.15);
        fg = Colors.orange;
        label = 'Maintenance';
        break;
      default:
        bg = Colors.grey.withValues(alpha: 0.15);
        fg = Colors.grey;
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  Widget _buildDriverStatusBadge(String status) {
    Color bg;
    Color fg;
    String label;

    switch (status.toLowerCase()) {
      case 'available':
        bg = const Color(0xFF10B981).withValues(alpha: 0.15);
        fg = const Color(0xFF10B981);
        label = 'Available';
        break;
      case 'on_trip':
        bg = Colors.blue.withValues(alpha: 0.15);
        fg = Colors.blue;
        label = 'On Trip';
        break;
      case 'off_duty':
        bg = Colors.grey.withValues(alpha: 0.15);
        fg = Colors.grey;
        label = 'Off Duty';
        break;
      default:
        bg = Colors.grey.withValues(alpha: 0.15);
        fg = Colors.grey;
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required VoidCallback onTap,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 28, color: Colors.grey),
          const SizedBox(height: 6),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey), textAlign: TextAlign.center),
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: AvailColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              elevation: 0,
            ),
            child: Text(buttonLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black)),
          ),
        ],
      ),
    );
  }
}
