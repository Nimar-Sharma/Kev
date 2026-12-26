# Kev

Kev is a macOS app that follows your Keynote presenter notes as you speak. It highlights the words you’ve covered and advances the slide when you finish your point. You can rehearse with automatic slide changes turned off.

**SwiftUI · Speech · Foundation Models · Keynote automation**

## Try it on your Mac

Use macOS 26 or later, Xcode 26 or later with Swift 6.2+, and Keynote. Your speech recognition language must support on-device recognition. **Decision Model** also requires an Apple Intelligence-capable Mac with Apple Intelligence enabled and the model available.

Open [Kev.xcodeproj](Kev.xcodeproj) in Xcode, select the **Kev** scheme and **My Mac**, then press **Command-R** to run. Press **Command-U** to run the tests.

To build from Terminal instead, run these commands from the project directory:

```sh
./build-app.sh -c release
open Kev.app
```

The script builds and signs the app locally and produces `Kev.zip` for local testing. The app requires no API key or third-party Swift packages.

1. Open a two-slide Keynote deck. Put “We tested the app in three rooms. The next slide shows our results.” in the first slide’s presenter notes.
2. Select **Speech Framework** and enable **Rehearsal only**. Click **Start listening** and grant the microphone, speech recognition and Keynote automation permissions when prompted.
3. Read the first sentence and pause. The highlight should follow your speech. Finish the notes and check for the “Would advance” message.
4. Stop listening, turn off rehearsal mode and try again to let Kev control Keynote. During playback, Keynote may play the next animation before changing slides.

## How it decides when to advance

| Mode | What Kev checks | When to use it |
| --- | --- | --- |
| **Speech Framework** | Matches the on-device transcript to your notes. The **Look ahead** control lets the matcher skip up to 15 words. | You follow a script closely. |
| **Decision Model** | Asks Apple’s on-device language model whether you expressed the final thought, using a typed `@Generable` response. | You paraphrase or change the order of your closing words. |

In Decision Model mode, try saying “We tried it in three rooms. You’ll see the results next.” Compare that with “I haven’t shown the results yet.” The prompt distinguishes a paraphrased ending from a negation. Model decisions can vary, so try both in rehearsal before a live talk.

Kev discards a decision if the transcript changes while it waits for the model. Before sending an advance command, it checks that the same deck, slide and playback mode are active. If the model is unavailable, stop listening and choose **Speech Framework**.

## Presenter controls

- **Floating Notes** shows two lines that follow your place. Choose when they appear, adjust their size and drag them to a second display. Check what your audience can see before sharing a screen.
- **Speaking pace** estimates words per minute over the last 15 seconds, including pauses. Set a target between 50 and 350 WPM to enable optional colour feedback.
- **Test next slide** sends an actual Keynote command when rehearsal mode is off. Use a practice deck to check the connection.

## Privacy and permissions

Kev requests on-device speech recognition and uses the local Foundation Models framework in Decision Model mode. The app reads presenter notes and controls Keynote through Apple Events. It stores overlay preferences locally. If access is denied, review **System Settings → Privacy & Security → Microphone, Speech Recognition and Automation**.

## Development

The Xcode project and Swift package share the same Swift files in `Sources` and `Tests`. Run `swift test` from the project root to test the package. The test suite covers transcript corrections, repeated endings, contractions, overlay positioning and speaking pace. To check microphone access, Keynote control and model behaviour, use the two-slide rehearsal above.

### Architecture

Kev uses Model-View-ViewModel (MVVM). [KevApp](Sources/Kev/App/KevApp.swift) connects the view model to the Mac’s speech recogniser, Keynote, the on-device model and the floating notes panel.

| Layer | Responsibility |
| --- | --- |
| [Models](Sources/Kev/Models) | Track slide identity, note matching, speech progress, speaking pace and caption layout. |
| [Views](Sources/Kev/Views) | Display the SwiftUI controls, highlighted words and floating AppKit panel. Send user actions to the view model. |
| [PresentationViewModel](Sources/Kev/ViewModels/PresentationViewModel.swift) | Coordinate permissions, slide changes, speech updates, rehearsal and advance decisions. Expose observable state to SwiftUI. |
| [Services](Sources/Kev/Services) | Handle microphone input, on-device transcription, model requests, Keynote automation and saved preferences. |

A new slide resets word matching. A speech recognition restart on the same slide preserves the transcript. The view model ignores callbacks from previous captures and checks that the transcript still matches before acting on a model decision.

[View model tests](Tests/KevTests/PresentationViewModelTests.swift) use simulated speech, Keynote and model responses. They cover permission failures, rehearsal, duplicate advance commands, stale model responses and capture restarts without requiring a microphone or an open presentation.
