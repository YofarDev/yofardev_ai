# Reply to message 2 (break the voice), sorted

Facts of 2026-12-26. Sorted the same day, in a copy of the app. Nothing below is in the product.

## Verdict

A good reply: of ten holes, seven are real, one is wrong, one is half right and one can't be settled without a real model. Its best find is the first: **a message sent while a reply is still being written lets the old reply go on talking between the new sentences**. But its cure for that one makes him stop looking like he is thinking after every send. A cure that works is below.

## Keep

| # | Hole | What the check showed | Cure |
| --- | --- | --- | --- |
| 1 | **The old reply talks over the new one** | Reproduced: "Old two", "Fresh one", "Old three", "Fresh two". Home blocks a second send while a reply is written; the text field of the chat details page doesn't | **Not the reply's**, see below |
| 4 | **Lists and "p. ex." are cut in the wrong place** | Reproduced: "1. Apples 2." then "Pears 3."; "Prends un fruit, p." then "ex." | The reply's works, whole or one letter at a time. Limit the list number to two digits, or a line starting with "2019." is cut too |
| 9 | **A sentence the player can't load loses its gestures** | Reproduced | The reply's works |
| 2 | **Stop doesn't free a voice stuck on reading the loudness** | Reproduced, with a read that never ends. Very unlikely for real: it is a small local file | The reply's works for the loudness read. Its time limit on loading was left out: the player already gives up after 30 s |
| 10 | **A clock set back reorders the sentences** | Reproduced: "Three", "One", "Two" | Remove the comparison of times. Works |
| 8 | **After more than 10 minutes away, sentences still waiting are deleted** | The cleanup does delete a waiting file. The absence itself was not played on a phone | Spare the files still waiting. **Not tried** |
| 7 | **An effect meant for the next place is dropped** | Read in the code: an effect written before the move is checked against the place he is leaving | Check when it fires instead. **Not tried**: it could fire before he has arrived |

### The cure for hole 1

The reply stops the old one inside the streaming service. By then "thinking" is already announced, so the stop erases it: he looks idle until the answer comes, at every send. Tried, and it fails even when nothing was playing. What works:

1. Stop the old reply in `ChatCubit.streamResponse`, **before** "typing" is announced.
2. In `TalkingCubit`, the short pause after speech must not lead to idle while a new reply is being written.

The existing chat, talking, stage and sentence tests pass with it, except three in `chat_cubit_switching_test.dart` that count the stops and now see one more.

## Decide by trying

- **Sending while he still speaks an older, finished reply**: cure 1 cuts him off at once. Today the new answer waits behind the old one. I would cut: you have moved on.
- **Hole 5, repeating himself after a tool**: true that the model isn't told what it said before the tool. Whether it then repeats itself needs a real model. Sending the text back is a small change.

## Refuse

- **Hole 3, he starts speaking while the app is away**: wrong. The player already waits for your return, and existing tests cover it.
- **Hole 6, three tool rounds end in silence without an error**: half wrong. An error is shown. What is true: the third request still offers tools, and their calls are dropped. Offering none is worth trying, but some providers may reject it.
- **Two syntheses at once**, a doubt of ours that the reply builds on: the voice package queues its calls. The abandoned sentence can only delay the next one.

## What the checks don't say

- Everything ran in tests with a fake player, voice and model. Nothing was heard on a phone.
- After cure 4, a sentence that really ends in a lone "p." is joined to the next one. Rare, and nothing is lost.
- Lists with dashes and no full stops are still read as one long sentence. The reply doesn't mention them.
- Seen along the way: the copies made for costume voices (`_fx.wav`) are never cleaned up if they were not played.

## If it is yes

1. Hole 1 with the cure above, then hole 4: the two you can hear.
2. Holes 9, 10 and 2: small, already tried.
3. Hole 8, with the forgotten costume copies.
4. Hole 7, once we know what he does if the effect is due before he arrives.
5. Hole 5 with a real model, and hole 6 with each provider.

Each one comes with its test.
