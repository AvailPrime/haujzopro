// List of Enums
enum AppRole { admin, shipper, business_shipper, user, driver }

enum TextSizes { small, medium, large }

enum ImageType { asset, network, memory, file }

enum OrderStatus { pending, processing, shipped, delivered, cancelled, returned }

enum BookingStatus { pending, confirmed, onTheWayToPickup, pickedUp, inTransit, delivered, cancelled }

enum PaymentMethods { mobilemoney, paypal, googlepay, applepay, visa, mastercard, creditcard, paystack, razorpay, paytm }

enum PaymentMethod { card, mobile_money, cashOnDelivery }

enum VehicleType { motor, car, van, truck, flatbed, container }

enum DriverStatus { online, offline, busy }
