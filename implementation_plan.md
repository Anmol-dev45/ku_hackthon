# Iris Tracking Module

This plan outlines the creation of the `EyeTrackerService` and its dependencies to fulfill Task 1 of the OculoFlow MVP.

## Proposed Changes

### 1. `lib/utils/one_euro_filter.dart`
The One Euro Filter is an adaptive low-pass filter for noisy UI input. It uses a first order low-pass filter with an adaptive cutoff frequency. At low speeds, a low cutoff stabilizing the signal (eliminating jitter). At high speeds, a high cutoff reduces lag.
- **[NEW]** `one_euro_filter.dart`

### 2. `lib/services/eye_tracker_service.dart`
This class will manage the camera stream, run MediaPipe Face Landmarker with iris refinement, apply the One Euro filter, and stream smoothed `(x, y)` coordinates.
- **[NEW]** `eye_tracker_service.dart`

## User Review Required

> [!IMPORTANT]
> To use the official MediaPipe Face Landmarker with Iris refinement natively in Flutter, we typically need to rely on a native bridge (Platform Channels) or an unofficial/experimental plugin since the direct Dart API for MediaPipe Face Landmarker hasn't reached full feature parity for Iris tracking on all platforms. 
> 
> **Question:** Should I create this service assuming a Platform Channel (Pigeon/MethodChannel) that fetches data from native Android, or should I write the Dart abstraction mapped to a popular Flutter package like `google_mlkit_face_detection` (which has limitations on Iris tracking)? 
> 
> For the truest "Iris refinement: true" and "Lite" model constraint on mid-range Android devices, doing the processing on the Android Native side (Kotlin) and streaming it back to Dart via EventChannel or using a MethodChannel is usually best. Please let me know your preference!

## Verification Plan
- Verify that `EyeTrackerService` outputs a distinct `Stream<Offset>` representing screen-space coordinates.
- Verify `OneEuroFilter` significantly drops micro-jitter mathematically.
