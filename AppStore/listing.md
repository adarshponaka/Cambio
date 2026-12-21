# App Store listing

Everything App Store Connect asks for, field by field. Screenshots come from `scripts/store-shots.sh` (into `AppStore/screenshots/`, not checked in).

## App Information

| Field | Value |
| --- | --- |
| Name | Cambio Cards |
| Subtitle | Card game for iMessage |
| Primary category | Games, subcategories Card and Family |
| Secondary category | Entertainment |
| Content rights | No, it doesn't contain, show or access third-party content |
| Age rating | Answer "None" or "No" to every question (no gambling, no user-generated content, no web access). Result: 4+ |
| Privacy Policy URL | https://adarshponaka.github.io/Cambio/privacy.html |

## App Privacy

Data collection: **No, we do not collect data from this app.** (No accounts, analytics, ads or servers. Moves travel inside iMessage between players.)

## Pricing and Availability

- Price: Free, all countries.
- Turn off "Make this app available" for **Mac (Apple silicon)** and **Apple Vision Pro**. Cambio is an iMessage-only app, which those platforms can't run (that's what ITMS-90863 and ITMS-90984 were about).

## Version 1.0

**Promotional text** (170 max, can change any time without review)

> Quick rounds, sneaky swaps and one bold call. Play Cambio with 2–4 friends right in your group chat, where every move is a message.

**Description**

> Cambio is a quick card game you play inside iMessage with 2–4 friends. There are no accounts to make and no waiting for everyone to be online at once. Start a game in any conversation, and every move arrives as a message.
>
> HOW IT WORKS
> • Everyone gets four face-down cards. You see your bottom two once, so memorize them.
> • On your turn, draw a card and swap it into your hand, or discard it.
> • Sevens to Queens and black Kings have powers: peek at one of your cards, spy on someone else's, swap two cards without looking, or look at a card and take it.
> • Spot a card that matches the top of the discard pile? Stack it to get rid of it, even if it's someone else's.
> • Think you have the lowest total? Call Cambio. Everyone else gets one last turn, then every card flips up. Call it wrong and you take 10 extra points.
>
> Lowest total wins. Jacks are 11, Queens 12 and black Kings 13. Red Kings are worth −1 and the two Jokers 0.
>
> MADE FOR GROUP CHATS
> • Take your turn whenever you open the chat.
> • The bubble always shows whose turn it is.
> • Rematch with one tap when the game ends.
>
> Free, with no ads and no in-app purchases.

**Keywords** (100 max)

```
card game,imessage,messages,group chat,friends,multiplayer,party,memory,golf,turn based,family,swap
```

**Support URL:** https://adarshponaka.github.io/Cambio/
**Marketing URL:** leave blank
**Copyright:** 2026 Adarsh Reddy Ponaka

**Screenshots:** upload `AppStore/screenshots/1-table.png` through `6-win.png`, in order, to the **6.9" iPhone** slot (1290×2796). If the page has a separate **iMessage App** tab, upload the same six there too.

**Build:** the first build after the switch to iPhone-only (build 2.1 or later). Build 1.1 still lists iPad.

## App Review Information

- Sign-in required: **No**
- Contact: your name, phone and email
- Notes:

> Cambio is an iMessage app with no home screen app. To test, use two devices or Apple IDs. On the first, open a Messages conversation with the second, tap the Cambio icon in the app strip above the keyboard, enter a nickname, tap Create game, and send the bubble. On the second device, tap the bubble, enter a nickname and tap Join game. The first player then taps Start game. Players take turns by tapping cards and the buttons at the bottom; each move sends a new bubble. No account or sign-in is needed.

## TestFlight (external testing)

**Beta App Description**

> Cambio is a quick card game you play inside iMessage with 2–4 friends. Everyone starts with four face-down cards and tries to finish with the lowest total. Peek, swap and stack cards, and call "Cambio" when you think you're lowest.

**What to Test**

> Start a game in any iMessage conversation, invite friends and play a full round. New in this build: two Jokers (worth 0), red Kings worth −1, black Kings that let you look at someone's card and take it, and a 10-point penalty for calling Cambio when you're not lowest. Everyone in a game needs this build. Tell us if anything looks wrong, a move doesn't send, or a bubble shows the wrong turn.

Feedback email: adarshponaka@gmail.com. Review notes: same as App Review above.
