package io.easynote.app

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import androidx.work.WorkManager

/**
 * Brings the upload of notebooks back after a restart. WorkManager loses its
 * jobs when the device restarts and counts on BOOT_COMPLETED to put them back,
 * which some tablets (Onyx Boox) never deliver. This job is kept by Android
 * itself; starting WorkManager is enough for it to put its own jobs back.
 */
class WakeJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        // Answered only once WorkManager has finished starting.
        WorkManager.getInstance(this).getWorkInfosForUniqueWork("send-notebooks")
            .addListener({ jobFinished(params, false) }, { it.run() })
        return true
    }

    override fun onStopJob(params: JobParameters) = false

    companion object {
        // Far from the numbers WorkManager gives to its own jobs, from 0 up.
        private const val ID = 1_000_000_000
        private const val HOUR = 60 * 60 * 1000L

        fun schedule(context: Context, on: Boolean) {
            val jobs = context.getSystemService(JobScheduler::class.java)
            if (!on) {
                jobs.cancel(ID)
            } else if (jobs.getPendingJob(ID) == null) {
                jobs.schedule(
                    JobInfo.Builder(ID, ComponentName(context, WakeJob::class.java))
                        .setPeriodic(HOUR)
                        .setPersisted(true)
                        .build(),
                )
            }
        }
    }
}
