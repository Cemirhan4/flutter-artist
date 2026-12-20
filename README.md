# Digi Studio — Flutter mobile app

EE471 Mini Project 4. A Flutter version of the Mini Project 3 AI Image & Chat Studio.

## Features
- Voice input via the phone's native speech recognition. Recognized text appears in the message field.
- SmolLM2 chat history with a Use as prompt action.
- Paint sends the prompt to the LAN backend and shows the PNG artwork.
- Resolution sends the generated artwork to the cloud Django endpoint.
- Colorize sends the original artwork to the cloud and shows the returned grayscale image.

## Run

```powershell
flutter pub get
flutter run --dart-define=LOCAL_URL=http://192.168.1.100:5009 --dart-define=CLOUD_URL=http://ee471-mp4-cemirhan4.belgiumcentral.azurecontainer.io:8000
```

Connect the phone and PC to the same Wi-Fi. Change both server URLs in the app's Settings.
Allow microphone access when prompted. Android and iOS permissions are defined in their platform manifests.

## Checks

```powershell
flutter analyze
flutter test
flutter build apk --debug
```
