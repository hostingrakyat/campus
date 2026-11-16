package com.hostingrakyat.mahasigma.services;

import android.app.Activity;
import android.content.Intent;
import com.google.android.play.core.appupdate.AppUpdateInfo;
import com.google.android.play.core.appupdate.AppUpdateManager;
import com.google.android.play.core.appupdate.AppUpdateManagerFactory;
import com.google.android.play.core.appupdate.AppUpdateOptions;
import com.google.android.play.core.install.InstallStateUpdatedListener;
import com.google.android.play.core.install.model.AppUpdateType;
import com.google.android.play.core.install.model.InstallStatus;
import com.google.android.play.core.install.model.UpdateAvailability;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.SignalInfo;
import org.godotengine.godot.plugin.UsedByGodot;
import org.json.JSONObject;
import java.util.Collections;
import java.util.Set;

/**
 * Mahasigma's player-retention services (owner rules 2026-11-16):
 * FCM topics, local comeback reminders, the share sheet, Google Play's own rating popup (In-App Review),
 * Play In-App Updates and, when the build has a Games Services id, Play Games leaderboards.
 * Everything reports back through one "service_event" signal carrying a small JSON object.
 */
public final class MahasigmaServices extends GodotPlugin {
    private AppUpdateManager updates;
    private InstallStateUpdatedListener installListener;

    public MahasigmaServices(Godot godot) { super(godot); }
    @Override public String getPluginName() { return "MahasigmaServices"; }
    @Override public Set<SignalInfo> getPluginSignals() {
        return Collections.singleton(new SignalInfo("service_event", String.class));
    }

    private void event(String kind, Object... pairs) {
        try {
            JSONObject object = new JSONObject().put("kind", kind);
            for (int i = 0; i + 1 < pairs.length; i += 2) object.put((String) pairs[i], pairs[i + 1]);
            String result = object.toString();
            runOnRenderThread(() -> emitSignal("service_event", result));
        } catch (Exception ignored) { /* Events are best effort. */ }
    }

    // --- Push ------------------------------------------------------------------------------

    /** FCM: subscribes to every topic in the comma separated list. Asks for the Android 13+ permission once. */
    @UsedByGodot public void startPush(String topicsCsv) {
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null || topicsCsv == null || topicsCsv.isEmpty()) { event("push", "ok", false); return; }
            askNotificationPermission(activity);
            if (!BuildConfig.HAS_FIREBASE) { event("push", "ok", false); return; }
            try {
                if (com.google.firebase.FirebaseApp.getApps(activity).isEmpty() && com.google.firebase.FirebaseApp.initializeApp(activity) == null) {
                    event("push", "ok", false);
                    return;
                }
                com.google.firebase.messaging.FirebaseMessaging messaging = com.google.firebase.messaging.FirebaseMessaging.getInstance();
                for (String topic : topicsCsv.split(",")) {
                    String t = topic.trim();
                    if (!t.isEmpty()) messaging.subscribeToTopic(t).addOnCompleteListener(task -> event("push", "topic", t, "ok", task.isSuccessful()));
                }
            } catch (Exception error) { event("push", "ok", false); }
        });
    }

    /** Leaves a topic, e.g. the old version topic after an update. */
    @UsedByGodot public void stopTopic(String topic) {
        if (!BuildConfig.HAS_FIREBASE || topic == null || topic.isEmpty()) return;
        try { com.google.firebase.messaging.FirebaseMessaging.getInstance().unsubscribeFromTopic(topic); } catch (Exception ignored) { }
    }

    private void askNotificationPermission(Activity activity) {
        if (android.os.Build.VERSION.SDK_INT >= 33 && activity.checkSelfPermission("android.permission.POST_NOTIFICATIONS") != android.content.pm.PackageManager.PERMISSION_GRANTED) {
            activity.requestPermissions(new String[] {"android.permission.POST_NOTIFICATIONS"}, 7302);
        }
    }

    /** Local "come back" reminder fired by the system even if the game is closed (inexact, battery friendly). */
    @UsedByGodot public void scheduleNotification(int id, int delaySeconds, String title, String body) {
        Activity activity = getActivity();
        if (activity == null || delaySeconds <= 0) return;
        android.app.AlarmManager alarms = (android.app.AlarmManager) activity.getSystemService(android.content.Context.ALARM_SERVICE);
        if (alarms == null) return;
        Intent intent = new Intent(activity, NotificationReceiver.class)
            .putExtra(NotificationReceiver.EXTRA_ID, id)
            .putExtra(NotificationReceiver.EXTRA_TITLE, title)
            .putExtra(NotificationReceiver.EXTRA_BODY, body);
        android.app.PendingIntent pending = android.app.PendingIntent.getBroadcast(activity, id, intent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT | android.app.PendingIntent.FLAG_IMMUTABLE);
        alarms.set(android.app.AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + delaySeconds * 1000L, pending);
    }

    @UsedByGodot public void cancelNotification(int id) {
        Activity activity = getActivity();
        if (activity == null) return;
        android.app.AlarmManager alarms = (android.app.AlarmManager) activity.getSystemService(android.content.Context.ALARM_SERVICE);
        Intent intent = new Intent(activity, NotificationReceiver.class);
        android.app.PendingIntent pending = android.app.PendingIntent.getBroadcast(activity, id, intent,
            android.app.PendingIntent.FLAG_NO_CREATE | android.app.PendingIntent.FLAG_IMMUTABLE);
        if (alarms != null && pending != null) alarms.cancel(pending);
    }

    // --- Small HTTPS GET with Android's own TLS stack (Godot's mbedtls fails on some devices) ---------

    /** Fetches a small text file (max 64 KB) and reports {"kind":"fetched","url","code","body"}. */
    @UsedByGodot public void fetchText(String url) {
        new Thread(() -> {
            int code = 0;
            String body = "";
            java.net.HttpURLConnection conn = null;
            try {
                conn = (java.net.HttpURLConnection) new java.net.URL(url).openConnection();
                conn.setConnectTimeout(10000);
                conn.setReadTimeout(10000);
                conn.setRequestProperty("Cache-Control", "no-cache");
                code = conn.getResponseCode();
                if (code == 200) {
                    java.io.InputStream in = conn.getInputStream();
                    java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
                    byte[] buf = new byte[4096];
                    int n;
                    while ((n = in.read(buf)) > 0 && out.size() < 65536) out.write(buf, 0, n);
                    in.close();
                    body = out.toString("UTF-8");
                }
            } catch (Exception error) {
                code = -1;
            } finally {
                if (conn != null) conn.disconnect();
            }
            event("fetched", "url", url, "code", code, "body", body);
        }).start();
    }

    /** JSON GET/POST for the hostingrakyat.co.id leaderboard; replies with event "http" carrying the tag.
     *  Error bodies (4xx JSON) are returned too. code 0 = network failure. */
    @UsedByGodot public void httpRequest(String tag, String method, String url, String payload) {
        new Thread(() -> {
            int code = 0;
            String body = "";
            java.net.HttpURLConnection conn = null;
            try {
                conn = (java.net.HttpURLConnection) new java.net.URL(url).openConnection();
                conn.setConnectTimeout(10000);
                conn.setReadTimeout(10000);
                conn.setRequestMethod("POST".equals(method) ? "POST" : "GET");
                conn.setRequestProperty("Cache-Control", "no-cache");
                conn.setRequestProperty("User-Agent", "Mahasigma-Android");
                if ("POST".equals(method)) {
                    byte[] data = payload.getBytes("UTF-8");
                    conn.setDoOutput(true);
                    conn.setRequestProperty("Content-Type", "application/json");
                    conn.setFixedLengthStreamingMode(data.length);
                    java.io.OutputStream os = conn.getOutputStream();
                    os.write(data);
                    os.close();
                }
                code = conn.getResponseCode();
                java.io.InputStream in = code >= 400 ? conn.getErrorStream() : conn.getInputStream();
                if (in != null) {
                    java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
                    byte[] buf = new byte[4096];
                    int n;
                    while ((n = in.read(buf)) > 0 && out.size() < 131072) out.write(buf, 0, n);
                    in.close();
                    body = out.toString("UTF-8");
                }
            } catch (Exception error) {
                code = 0;
            } finally {
                if (conn != null) conn.disconnect();
            }
            event("http", "tag", tag, "code", code, "body", body);
        }).start();
    }

    // --- Share -------------------------------------------------------------------------------

    /** Android share sheet with a PNG from the game's files dir (Godot's FileProvider) and a message. */
    @UsedByGodot public void shareImage(String path, String text) {
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null) return;
            Intent send = new Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, text == null ? "" : text);
            java.io.File file = path == null || path.isEmpty() ? null : new java.io.File(path);
            if (file != null && file.exists()) {
                android.net.Uri uri = androidx.core.content.FileProvider.getUriForFile(activity, activity.getPackageName() + ".fileprovider", file);
                send.setType("image/png").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            } else {
                send.setType("text/plain");
            }
            try {
                activity.startActivity(Intent.createChooser(send, null));
                event("shared", "ok", true);
            } catch (Exception error) { event("shared", "ok", false); }
        });
    }

    // --- Rating popup (Play In-App Review) ---------------------------------------------------

    /** Google Play's own rating sheet. Play decides whether it actually shows (quota), so no result is reported. */
    @UsedByGodot public void requestReview() {
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null) return;
            try {
                ReviewManager manager = ReviewManagerFactory.create(activity);
                manager.requestReviewFlow().addOnCompleteListener(request -> {
                    if (!request.isSuccessful()) { event("review", "ok", false); return; }
                    manager.launchReviewFlow(activity, request.getResult()).addOnCompleteListener(done -> event("review", "ok", true));
                });
            } catch (Exception error) { event("review", "ok", false); }
        });
    }

    // --- Play In-App Updates -----------------------------------------------------------------

    /**
     * Checks Play for a newer build. Priority 4-5 (set at upload) or "critical" starts an immediate (blocking)
     * update; otherwise a flexible download starts and "update_ready" asks the game to offer a restart.
     */
    @UsedByGodot public void checkUpdate(boolean critical) {
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null) return;
            try {
                if (updates == null) updates = AppUpdateManagerFactory.create(activity);
                updates.getAppUpdateInfo().addOnCompleteListener(task -> {
                    if (!task.isSuccessful()) { event("update", "available", false); return; }
                    AppUpdateInfo info = task.getResult();
                    if (info.installStatus() == InstallStatus.DOWNLOADED) { event("update_ready"); return; }
                    if (info.updateAvailability() != UpdateAvailability.UPDATE_AVAILABLE
                            && info.updateAvailability() != UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS) {
                        event("update", "available", false);
                        return;
                    }
                    boolean immediate = (critical || info.updatePriority() >= 4) && info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE);
                    int type = immediate ? AppUpdateType.IMMEDIATE : AppUpdateType.FLEXIBLE;
                    if (!info.isUpdateTypeAllowed(type)) { event("update", "available", true, "started", false); return; }
                    if (type == AppUpdateType.FLEXIBLE && installListener == null) {
                        installListener = state -> { if (state.installStatus() == InstallStatus.DOWNLOADED) event("update_ready"); };
                        updates.registerListener(installListener);
                    }
                    updates.startUpdateFlow(info, activity, AppUpdateOptions.newBuilder(type).build());
                    event("update", "available", true, "started", true, "immediate", immediate);
                });
            } catch (Exception error) { event("update", "available", false); }
        });
    }

    /** Installs a downloaded flexible update (the app restarts). */
    @UsedByGodot public void completeUpdate() {
        runOnUiThread(() -> { if (updates != null) updates.completeUpdate(); });
    }

    // --- Play Games leaderboards ----------------------------------------------------------------

    @UsedByGodot public boolean hasLeaderboards() { return BuildConfig.HAS_GAMES; }

    @UsedByGodot public void submitScore(String leaderboardId, long score) {
        if (!BuildConfig.HAS_GAMES || leaderboardId == null || leaderboardId.isEmpty()) return;
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null) return;
            try {
                com.google.android.gms.games.PlayGames.getLeaderboardsClient(activity).submitScore(leaderboardId, score);
            } catch (Exception ignored) { }
        });
    }

    @UsedByGodot public void showLeaderboard(String leaderboardId) {
        if (!BuildConfig.HAS_GAMES) { event("leaderboard", "ok", false); return; }
        runOnUiThread(() -> {
            Activity activity = getActivity();
            if (activity == null) return;
            try {
                com.google.android.gms.games.PlayGames.getGamesSignInClient(activity).signIn().addOnCompleteListener(signed -> {
                    com.google.android.gms.games.LeaderboardsClient board = com.google.android.gms.games.PlayGames.getLeaderboardsClient(activity);
                    (leaderboardId == null || leaderboardId.isEmpty() ? board.getAllLeaderboardsIntent() : board.getLeaderboardIntent(leaderboardId))
                        .addOnSuccessListener(intent -> { activity.startActivityForResult(intent, 7303); event("leaderboard", "ok", true); })
                        .addOnFailureListener(error -> event("leaderboard", "ok", false));
                });
            } catch (Exception error) { event("leaderboard", "ok", false); }
        });
    }

    @Override public android.view.View onMainCreate(Activity activity) {
        if (BuildConfig.HAS_GAMES) {
            try { com.google.android.gms.games.PlayGamesSdk.initialize(activity); } catch (Exception ignored) { }
        }
        return null;
    }

    @Override public void onMainDestroy() {
        if (updates != null && installListener != null) updates.unregisterListener(installListener);
    }
}
