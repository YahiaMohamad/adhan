package com.salahpath.app.adhan_app

import android.app.Activity
import androidx.core.content.ContextCompat
import androidx.credentials.ClearCredentialStateRequest
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.plugin.common.MethodChannel

/** Optional Google sign-in: returns the chosen account's email, nothing else is stored. */
object GoogleAccount {
    fun signIn(activity: Activity, webClientId: String, result: MethodChannel.Result) {
        if (webClientId.isBlank()) {
            result.success(mapOf("error" to "الدخول بجوجل لسه مش شغال في النسخة دي."))
            return
        }
        try {
            val request = GetCredentialRequest.Builder()
                .addCredentialOption(GetSignInWithGoogleOption.Builder(webClientId).build())
                .build()
            CredentialManager.create(activity).getCredentialAsync(
                activity, request, null, ContextCompat.getMainExecutor(activity),
                object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                    override fun onResult(response: GetCredentialResponse) {
                        val c = response.credential
                        val email = if (c is CustomCredential &&
                            c.type == GoogleIdTokenCredential.TYPE_GOOGLE_ID_TOKEN_CREDENTIAL
                        ) GoogleIdTokenCredential.createFrom(c.data).id else null
                        result.success(
                            if (email != null) mapOf("email" to email)
                            else mapOf("error" to "معرفناش ندخل بالحساب ده.")
                        )
                    }

                    override fun onError(e: GetCredentialException) {
                        result.success(
                            mapOf(
                                "error" to if (e is GetCredentialCancellationException) "لغيت الدخول."
                                else "الدخول منفعش. اتأكد من النت وجرّب تاني."
                            )
                        )
                    }
                })
        } catch (e: Exception) {
            result.success(mapOf("error" to "الدخول منفعش على الموبايل ده."))
        }
    }

    fun signOut(activity: Activity) {
        try {
            CredentialManager.create(activity).clearCredentialStateAsync(
                ClearCredentialStateRequest(), null, ContextCompat.getMainExecutor(activity),
                object : CredentialManagerCallback<Void?, ClearCredentialException> {
                    override fun onResult(result: Void?) {}
                    override fun onError(e: ClearCredentialException) {}
                })
        } catch (e: Exception) {
        }
    }
}
