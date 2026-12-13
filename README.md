# Selam (ሰላም): a Tigrinya learning companion for iOS

A game-style app (lesson path, XP, streaks, hearts) for heritage and diaspora learners of
Tigrinya. Many of these learners understand the language at home but never learned to read
or write the Ge'ez script (ፊደል).

## The problem it's designed around

Large language models are unreliable at Tigrinya. They misspell Ge'ez, mix in Amharic, and
use the wrong gender forms. A learning app can't show a learner text that might be wrong.
So the app separates **what to say** from **how it's written**:

| Job | Who does it | Why |
|---|---|---|
| Tigrinya text | `phrases.json`, a phrase bank reviewed by native speakers | The only source of Ge'ez in the app |
| Grading your writing | `WritingGrader`, deterministic code | Uses how the script is built, so the result is always the same |
| Understanding what you typed | `PhraseMatcher`, which maps your text to a bank phrase | The AI never has to read raw Tigrinya |
| Choosing the next line and coaching | Claude | It's good at conversation flow and explaining in English |

### How the AI is constrained (`AI/ClaudePartner.swift`)
1. The learner's input is matched to the bank and graded **before** the AI sees it. The AI
   only gets an English summary, for example: *meant [im_fine] "I'm fine"; spelling 83%
   correct; issues: right consonant, but you need the 1st form…*
2. The reply goes through **structured outputs** (a JSON schema). `reply_phrase_id` is an
   `enum` of the scenario's allowed phrase IDs, so the model can't return anything outside
   the bank.
3. The English coaching note has every Ethiopic character removed
   (`GeezText.strippingEthiopic`) as a second safeguard.
4. If the API fails, refuses, or returns an ID that isn't allowed, that turn falls back to
   the offline script. The conversation keeps going.
5. The learner's name (from "My name is _") is never sent to the API.

### Script-aware writing feedback (`Core/Fidel.swift`, `Core/WritingGrader.swift`)
Unicode lays out the fidel as a consonant plus 8 vowel forms (orders), so the grader can say
more than "wrong":
- **Wrong vowel:** `ስ → ሰ`: right consonant, but you need the 1st form “ä”, not the 6th form.
- **Initial ኣ:** Tigrinya writes a word-initial “a” with ኣ, not አ.
- **Look-alikes:** `ሸ` vs `ሰ` look alike but sound different. Check the small mark on top.
- **Homophones:** `ሠ` vs `ሰ` sound the same. These are accepted, with a note on the usual spelling.
- Missing or extra spaces and letters, scored with a weighted edit distance.

## Features
- **Learn:** 6 units, 13 lessons. Exercises: new-phrase cards with a letter-by-letter
  breakdown, multiple choice, sentence building with word tiles, matching pairs, and writing
  in Ge'ez. Missed exercises come back later in the lesson. Each wrong answer costs a heart.
- **Talk:** 3 role-play scenarios: meeting someone at a wedding, coffee with an aunt (practises
  the respectful plural forms), and shopping at the market. The partner uses the right
  masculine or feminine forms for you. You can type in Ge'ez with the built-in keyboard, or
  in Latin letters (it's recognised, then you're nudged toward Ge'ez).
- **Write:** free writing practice. Each phrase spelled perfectly earns a heart back. There's
  also an interactive fidel chart that points out look-alike letters.
- **Levels and Tigrinya instructions:** finishing a unit raises your level. From Level 2, lesson
  instructions ("What does this mean?", "Check", "Continue"...) switch to Ge'ez, using the
  feminine or masculine command form that matches the learner. Tap any instruction to see its
  transliteration and English. The wording comes from `Resources/instructions.json`, which is
  checked like the phrase bank, and the switch can be turned off in **Me**.
- **Custom Ge'ez keyboard:** iOS has no built-in Tigrinya keyboard. Tap a consonant, then
  pick its vowel form.

- **Pronunciation:** every new word has a speaker button. iOS has no Tigrinya (or Amharic)
  voice, and a computer voice reading the spelling would get ቀ, ጠ, ጸ and ሐ wrong. So, like the
  text, every sound is from a real person:
  - **Me → Pronunciations** lets a native speaker record each phrase on the phone (tap the
    microphone, speak, tap to stop). **Share recordings** exports the clips.
  - To ship audio to everyone, put the clips in `Selam/Resources/Audio/`, named by phrase id
    (`selam.m4a`, `im_fine.m4a`, …). Bundled clips take priority over ones recorded on the phone.
  - A phrase with no recording shows a crossed-out speaker that explains how to add one.
- **More than one right answer:** written answers are checked against the phrase, its
  verified `alternatives` in `phrases.json` (e.g. ቻው, from the Italian "ciao", for goodbye),
  and its forms for other listeners (ደሓን ኩን / ደሓን ኩኒ / ደሓን ኩኑ). Another valid form is
  accepted with a note explaining who it's for (`Core/AnswerKey.swift`).
- **Visible spaces:** while writing, each typed space shows as a faint ␣ and a cursor shows
  where the next letter goes.

## Run it
Requires **Xcode 16 or later** (the project uses folder-synced groups) and iOS 17 or later.
1. Open `Selam.xcodeproj` and pick an iPhone simulator.
2. Run. Everything works offline in scripted mode.
3. Optional: in the **Me** tab, paste an Anthropic API key to turn on the AI partner (model
   `claude-opus-5-5`, low effort for fast replies). The key is stored in the Keychain. This
   is for a prototype only: a shipped app should send requests through its own server.

Core logic tests don't need Xcode:
```bash
./Tests/run.sh
```

## Before release
- **Have native speakers review every entry in `Selam/Resources/phrases.json` and `instructions.json`.** They're
  marked DRAFT, and each entry has a `reviewedBy` field to fill in. The whole design depends
  on this bank being correct.
- All 66 phrases now have recordings in `Selam/Resources/Audio/` (iOS has no Tigrinya
  text-to-speech voice). Have a native speaker check them along with the phrase bank.
- Have a native speaker add more `alternatives` to `phrases.json` where Tigrinya has several
  common ways to say something.
- Move the API call behind a backend.

## Layout
```
Selam/Core       Models, Fidel (script logic), WritingGrader, PhraseMatcher, ExerciseGenerator
Selam/AI         DialoguePartner (scripted), ClaudePartner, ConversationSession, Keychain
Selam/Views      SwiftUI screens, FidelKeyboard, Theme
Selam/Resources  phrases.json, curriculum.json, scenarios.json
Tests            Foundation-only test runner (620 checks)
```
