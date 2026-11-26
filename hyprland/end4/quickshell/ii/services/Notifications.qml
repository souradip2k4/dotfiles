pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root
    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        property list<var> actions: notification?.actions.map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })) ?? []
        // Spec: an action with identifier "default" is what gets triggered when the notification itself is clicked
        property bool hasDefaultAction: actions.some((action) => action.identifier === "default")
        property string desktopEntry: notification?.desktopEntry ?? "" // Saved to disk so restored notifications can still open their app
        // Live notifications react to clicks only through their default action; restored ones (no server object) open their app
        property bool clickable: hasDefaultAction || (!notification
            && DesktopEntries.applications.values.length >= 0 // Re-evaluate once desktop entries have loaded
            && root.resolveDesktopEntry(desktopEntry, appName) !== null)
        property bool popup: false
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        property Timer timer

        onNotificationChanged: {
            if (notification === null) {
                root.discardNotification(notificationId);
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "desktopEntry": notif.desktopEntry,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        return JSON.stringify(notifToJSON(notif), null, 2);
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif.notificationId === notificationId);
            const notifObject = root.list[index];
            print("[Notifications] Notification timer triggered for ID: " + notificationId + ", transient: " + notifObject?.isTransient);
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    property bool silent: false
    property int unread: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif.popup);
    property bool popupInhibited: (GlobalStates?.sidebarRightOpen ?? false) || silent
    property var latestTimeForApp: ({})
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(list.map((notif) => notifToJSON(notif)), null, 2);
    }
    
    onListChanged: {
        // Update latest time for each app
        root.list.forEach((notif) => {
            if (!root.latestTimeForApp[notif.appName] || notif.time > root.latestTimeForApp[notif.appName]) {
                root.latestTimeForApp[notif.appName] = Math.max(root.latestTimeForApp[notif.appName] || 0, notif.time);
            }
        });
        // Remove apps that no longer have notifications
        Object.keys(root.latestTimeForApp).forEach((appName) => {
            if (!root.list.some((notif) => notif.appName === appName)) {
                delete root.latestTimeForApp[appName];
            }
        });
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = {};
        list.forEach((notif) => {
            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0
                };
            }
            groups[notif.appName].notifications.push(notif);
            // Always set to the latest time in the group
            groups[notif.appName].time = latestTimeForApp[notif.appName] || notif.time;
        });
        return groups;
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property list<string> appNameList: appNameListForGroups(root.groupsByAppName)
    property list<string> popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    signal notify(notification: var);
    signal discard(id: int);
    signal discardAll();
    signal timeout(id: var);

	NotificationServer {
        id: notifServer
        // actionIconsSupported: true
        actionsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = [...root.list, newNotifObject];

            // Popup
            if (!root.popupInhibited) {
                newNotifObject.popup = true;
                if (notification.expireTimeout != 0) {
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": notification.expireTimeout < 0 ? (Config?.options.notifications.timeout ?? 7000) : notification.expireTimeout,
                    });
                }
                root.unread++;
            }
            root.notify(newNotifObject);
            // console.log(notifToString(newNotifObject));
            notifFileView.setText(stringifyList(root.list));
        }
    }

    function markAllRead() {
        root.unread = 0;
    }

    function discardNotification(id) {
        console.log("[Notifications] Discarding notification with ID: " + id);
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            root.list.splice(index, 1);
            notifFileView.setText(stringifyList(root.list));
            triggerListChange()
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
        root.discard(id); // Emit signal
    }

    function discardAllNotifications() {
        root.list = []
        triggerListChange()
        notifFileView.setText(stringifyList(root.list));
        notifServer.trackedNotifications.values.forEach((notif) => {
            notif.dismiss()
        })
        root.discardAll();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        root.list[index]?.timer?.stop(); // No timer when the notification never expires or popups were inhibited
    }

    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif.notificationId === id);
        if (root.list[index] != null)
            root.list[index].popup = false;
        root.timeout(id);
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
    }

    function attemptInvokeAction(id, notifIdentifier) {
        console.log("[Notifications] Attempting to invoke action with identifier: " + notifIdentifier + " for notification ID: " + id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        console.log("Notification server index: " + notifServerIndex);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            // console.log("Action found: " + JSON.stringify(action));
            if (action) action.invoke()
            else console.log("[Notifications] Action not found: " + notifIdentifier)
        } 
        else {
            console.log("Notification not found in server: " + id)
        }
        root.discardNotification(id);
    }

    // Handles a click on the notification itself:
    //  - live notification with a "default" action: invoke it, then focus the app (or launch it if it's closed)
    //  - restored notification (no server object, e.g. after a restart): focus or launch its app
    //  - live notification without a default action: nothing
    // Returns whether anything was done.
    function attemptInvokeDefaultAction(id) {
        const notifServerNotif = notifServer.trackedNotifications.values.find((notif) => notif.id + root.idOffset === id);
        if (notifServerNotif) {
            if (!notifServerNotif.actions.some((action) => action.identifier === "default"))
                return false;
            // Read these before invoking: invoke() closes the notification and the object goes away
            const hint = notifServerNotif.desktopEntry;
            const appName = notifServerNotif.appName;
            root.attemptInvokeAction(id, "default");
            GlobalStates.sidebarRightOpen = false;
            root.focusOrLaunchApp(hint, appName, true);
            return true;
        }

        const notif = root.list.find((notif) => notif.notificationId === id);
        if (!notif || !root.resolveDesktopEntry(notif.desktopEntry, notif.appName))
            return false;
        const hint = notif.desktopEntry;
        const appName = notif.appName;
        GlobalStates.sidebarRightOpen = false;
        root.focusOrLaunchApp(hint, appName);
        root.discardNotification(id);
        return true;
    }

    function normalizeAppName(name) {
        return (name ?? "").toLowerCase().replace(/\.desktop$/, "").replace(/\s+/g, "-");
    }

    // Exact lookups only (no fuzzy matching), so the wrong app is never launched.
    // The desktop-entry hint is the app's own identity: when present, it's the only thing used,
    // because app names can be shared by different apps. The app name is a fallback for apps sending no hint.
    // Entries hidden from the app launcher (NoDisplay=true, e.g. background services) are ignored.
    function resolveDesktopEntry(hint, appName) {
        const ids = hint ? [hint.replace(/\.desktop$/, "")] : [root.normalizeAppName(appName)];
        for (const id of ids) {
            if (!id) continue;
            const entry = DesktopEntries.byId(id);
            if (entry && !entry.noDisplay) return entry;
        }
        return null;
    }

    property var lastLaunchTimes: ({}) // desktop entry id -> timestamp (ms)
    property int launchCooldown: 5000 // Don't launch the same app twice within this window (slow starts, double clicks)

    // After a click on a live notification, the app itself raises the exact window the notification
    // belongs to (Hyprland focuses it via misc:focus_on_activate). We never focus anything in that case,
    // so we can't race with the app; we only launch the app if it has no window (i.e. it's closed).
    // Restored notifications (after a restart) can't reach the app, so for them we focus its most
    // recently used window ourselves, or launch it.
    function focusOrLaunchApp(hint, appName, appHandlesFocus = false) {
        if (focusAppWindowProc.running) return; // A request is already in flight
        const entry = root.resolveDesktopEntry(hint, appName);
        // Wayland windows use the desktop id as class; XWayland windows use the entry's StartupWMClass
        const names = [entry?.id, entry?.startupClass, hint, hint ? "" : appName] // App name only without a hint (see resolveDesktopEntry)
            .map((name) => root.normalizeAppName(name))
            .filter((name, index, all) => name.length > 0 && all.indexOf(name) === index);
        if (names.length === 0) return;
        focusAppWindowProc.names = names;
        focusAppWindowProc.entry = entry;
        focusAppWindowProc.appHandlesFocus = appHandlesFocus;
        focusAppWindowProc.running = true;
    }

    function launchApp(entry) {
        const now = Date.now();
        if (now - (root.lastLaunchTimes[entry.id] ?? 0) < root.launchCooldown) {
            console.log("[Notifications] Not launching " + entry.id + " again (launched moments ago)");
            return;
        }
        root.lastLaunchTimes[entry.id] = now;
        console.log("[Notifications] App not running, launching " + entry.id);
        if (!entry.runInTerminal) {
            entry.execute();
        } else { // Same approach as the app launcher (services/LauncherSearch.qml)
            Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${StringUtils.shellSingleQuoteEscape(entry.command.join(' '))}'`]);
        }
    }

    Process {
        id: focusAppWindowProc
        property var names: []
        property var entry: null
        property bool appHandlesFocus: false
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let clients = [];
                try {
                    clients = JSON.parse(this.text);
                } catch (e) {
                    // Can't tell whether the app is running: do nothing rather than risk a duplicate launch
                    console.log("[Notifications] Could not read hyprctl clients: " + e);
                    return;
                }
                const matches = (windowClass) => {
                    const c = (windowClass ?? "").toLowerCase();
                    return c.length > 0 && focusAppWindowProc.names.some((name) => c === name || c.endsWith("." + name));
                };
                const candidates = clients
                    .filter((client) => client.mapped && (matches(client.class) || matches(client.initialClass)))
                    .sort((a, b) => a.focusHistoryID - b.focusHistoryID); // 0 = most recently focused
                if (candidates.length > 0 && focusAppWindowProc.appHandlesFocus) {
                    console.log("[Notifications] " + candidates[0].class + " is running, leaving focus to the app");
                } else if (candidates.length > 0) {
                    console.log("[Notifications] Focusing " + candidates[0].class + " window");
                    Hyprland.dispatch(`hl.dsp.focus({window = "address:${candidates[0].address}"})`); // Lua dispatcher syntax (Hyprland 0.57+), as in waffle/taskView/TaskViewWindow.qml
                } else if (focusAppWindowProc.entry) {
                    root.launchApp(focusAppWindowProc.entry);
                } else {
                    console.log("[Notifications] No window and no desktop entry for " + JSON.stringify(focusAppWindowProc.names));
                }
            }
        }
    }

    function triggerListChange() {
        root.list = root.list.slice(0)
    }

    function refresh() {
        notifFileView.reload()
    }

    Component.onCompleted: {
        refresh()
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
        onLoaded: {
            const fileContents = notifFileView.text()
            root.list = JSON.parse(fileContents).map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    "actions": [], // Notification actions are meaningless if they're not tracked by the server or the sender is dead
                    "desktopEntry": notif.desktopEntry ?? "",
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif.notificationId)
            })

            console.log("[Notifications] File loaded")
            root.idOffset = maxId
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                root.list = []
                notifFileView.setText(stringifyList(root.list));
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }
}
