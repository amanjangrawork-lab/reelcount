package com.reelcount

import android.app.Application
import com.reelcount.db.ReelCountDatabase
import com.reelcount.notifications.NotificationChannels
import com.reelcount.widget.ReelCountWidget

class ReelCountApp : Application() {
    override fun onCreate() {
        super.onCreate()

        // Create notification channels as early as possible so the foreground
        // service and the blocker can post immediately.
        NotificationChannels.ensureCreated(this)

        // Warm the Room singleton off the main thread so the first
        // accessibility event does not pay database creation cost.
        Thread {
            ReelCountDatabase.get(this)
            // Picks up the new day's total (midnight reset) for the widget.
            ReelCountWidget.refresh(this)
        }.start()
    }
}
