# Reels and video uploads

Where Reels stand, what opening posting to everyone needs, and how to make
posting and watching fast. Written 2026-12-28.

## What is live (since 2026-12-18)

- **Upload:** the phone sends the video straight to Cloudflare R2 (Active
  Storage DirectUpload), with a fallback through our server. Up to 90 seconds
  (`Reel::MAX_SECONDS`) and 200 MB (`Reel::MAX_BYTES`).
- **Processing:** `ReelProcessingJob` (bulk queue) runs `ReelTranscoder`
  (ffmpeg, under `nice`). It makes:
  - `hd.mp4`: up to 720x1280, H.264 + AAC, CRF 23, max about 2.5 Mbit/s
  - `sd.mp4`: up to 480x854, CRF 27, max about 0.9 Mbit/s, for slow
    connections and data saver
  - a cover image

  Both MP4s use `+faststart`, so they play before they finish downloading.
  The job strips metadata (location and so on) and deletes the original.
- **Watching:** `/reels` full-screen player, the Reels row under the day's
  verse in the feed, comments, sharing, sending in chat, adding to a status.
- **Who can post:** admins only (`Reel.can_post?`).

## Infrastructure check

| Item | Today | Enough? |
|---|---|---|
| Server | 8 cores, 15 GB RAM, nearly idle | Yes. About 20 to 60 s of CPU per reel, so hundreds a day is fine |
| Disk | 111 GB free | Yes. Videos don't stay on the server |
| Storage (R2) | About 25 MB per reel (both sizes + cover) | Yes. 1,000 reels is about 25 GB, roughly $0.40 a month |
| Watching | R2, no egress fees | Yes. Views cost $0 |
| Background jobs | SolidQueue bulk queue | Yes |

If it grows past several hundred uploads a day, move processing to
**Cloudflare Stream**: about $5 per 1,000 minutes stored plus $1 per 1,000
minutes watched, adaptive streaming included, and no load on our server. Not
needed yet.

## Before everyone can post

1. **Video moderation (must have).** Only the caption gets the AI check today.
   Check frames from the video itself (nudity, violence) with the same AI
   moderation used for images; hold anything doubtful for review.
2. **Report button on reels (must have).** Viewers can't report a reel yet.
   Reported reels need to show in the admin queue.
3. **Limits.** For example, 3 reels a day per member at first, and accounts
   must be a few days old or have a verified email, to stop spam and bots.
4. **Who posts first.** Everyone, or verified members first. The founder's
   call. Not decided yet.
5. **Posting from the apps.** Check "pick a video" inside the iPhone and
   Android apps, not just the website.
6. **Music and copyright.** A line on the posting screen ("only post music you
   have rights to"), and takedown on report.
7. **Housekeeping.** Roll the R2 secret key that was pasted in chat.

Items 1 to 3 and 5 are about a day of work. Nothing needs buying.

## Why 200 MB

It is only the most we accept from a phone camera. Phones record big files:
one minute at 1080p or 4K is roughly 60 to 350 MB, so a lower cap would refuse
many 90-second clips. Viewers never download the original:

| | A 60-second reel |
|---|---|
| Uploaded from the phone | 60 to 200 MB |
| What viewers get (720p) | about 15 MB |
| Data saver (480p) | about 6 MB |

## Quality

720p is sharp on any phone screen. A 1080p version would be about 35 MB a
minute: twice the data for viewers, which matters where data is expensive.
Recommendation: keep 720p for playback, and add 1080p later for Wi-Fi and
desktop viewers only.

## Speed

Where the time goes today:

| Step | Time today |
|---|---|
| 1. Upload from phone | 1 to 5 minutes for 100 MB on typical mobile data (the slow part) |
| 2. Our server converting it | 20 to 60 seconds |
| 3. A viewer pressing play | About 1 to 2 seconds before it starts |

How to make it fast:

1. **Shrink the video on the phone before uploading.** The apps export at
   720p first, so 100 MB becomes about 15 MB and uploads in 10 to 30 seconds.
   The biggest win; it is how TikTok and Instagram do it. Needs an update to
   the iPhone and Android apps.
2. **Show the reel as soon as the upload finishes.** It appears as
   "processing" in the poster's own feed while the server works, so the
   conversion wait isn't felt.
3. **Instant playback.**
   - Preload the next reel while the current one plays, so swiping is instant.
   - Play the 480p version first on slow connections.
   - Later, adaptive streaming (Cloudflare Stream) adjusts quality as the
     network changes and starts in under a second.
