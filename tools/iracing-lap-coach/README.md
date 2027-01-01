# iRacing Lap Coach

One page that reads iRacing recordings (`.ibt`) and shows where lap time is lost, corner by corner. It is for driving in iRacing and is not part of the game.

- Open `iRacing-Lap-Coach.html` in a browser and drop recordings on it. Nothing is uploaded.
- Record in iRacing with Alt+L. At least five laps give useful advice.
- **Target**: your own best corners joined into one lap. **Estimate**: roughly what the car could do with the grip and braking already shown. It needs three clean laps.
- `node check.js` runs the calculation on made-up laps with known mistakes and prints what it finds.

Tested only with made-up laps so far, not with a real iRacing recording. The limits that decide when advice is given are ASSUMED.
