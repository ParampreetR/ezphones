# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

Android is the recommended first live-control target based on the known RFCOMM transport. The existing web and Linux runners can serve as UI previews with a fake device. Other live targets remain open pending transport evidence.

## Product purpose

Let an owner of realme Buds Air 5 check battery levels, set their listening mode, manage the three supported feature switches, and find the earbuds from a Flutter app.

## Operating context

The owner pairs the earbuds in Android Bluetooth settings and selects them in ezphones. The app uses a local connection and presents the current state reported by the earbuds. No backend or account is planned for the first release.

## Evidence on hand

Headset Studio implements the reference behavior. [The local archive](reference/README.md) contains its protocol code, tests, and APK analysis. Physical device confirmation is an implementation milestone.
