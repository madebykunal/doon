package com.madebykunal.doon.ui.account

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.madebykunal.doon.lib.Dates
import com.madebykunal.doon.state.Account
import com.madebykunal.doon.state.AuthResult
import com.madebykunal.doon.state.DialogAction
import com.madebykunal.doon.state.Dialogs
import com.madebykunal.doon.state.Nav
import com.madebykunal.doon.state.Prefs
import com.madebykunal.doon.state.SheetRoute
import com.madebykunal.doon.state.Snack
import com.madebykunal.doon.ui.components.Field
import com.madebykunal.doon.ui.components.LocalSheetClose
import com.madebykunal.doon.ui.components.OptionRow
import com.madebykunal.doon.ui.components.SheetFrame
import com.madebykunal.doon.ui.components.Txt
import com.madebykunal.doon.ui.components.tap
import com.madebykunal.doon.ui.theme.GUTTER
import com.madebykunal.doon.ui.theme.Space
import com.madebykunal.doon.ui.theme.Type
import com.madebykunal.doon.ui.theme.colors
import kotlinx.coroutines.launch

private const val MIN_PASSWORD = 8

@Composable
fun AccountSheet(startCreating: Boolean, fromOnboarding: Boolean) {
    val c = colors
    val close = LocalSheetClose.current
    val scope = rememberCoroutineScope()
    val passwordFocus = remember { FocusRequester() }
    var creating by remember { mutableStateOf(startCreating) }
    var address by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<String?>(null) }

    val email = address.trim()
    val ready = !busy && email.contains('@') && email.contains('.') && password.length >= (if (creating) MIN_PASSWORD else 1)

    val submit = submit@{
        if (!ready) return@submit
        busy = true
        error = null
        notice = null
        scope.launch {
            val result = if (creating) Account.createAccount(email, password) else Account.logIn(email, password)
            busy = false
            when (result) {
                AuthResult.Done -> {
                    if (fromOnboarding) Prefs.setOnboarded(true)
                    Snack.show(if (creating) "Account created. Syncing" else "Logged in. Syncing")
                    close()
                }
                AuthResult.ConfirmEmail -> {
                    creating = false
                    password = ""
                    notice = "Check your inbox for a link to confirm $email, then log in here."
                }
                is AuthResult.Failed -> error = result.message
            }
        }
        Unit
    }

    SheetFrame(if (creating) "Create account" else "Log in", tall = true) {
        Label("Email")
        Field(
            address, { address = it; error = null }, "you@example.com",
            Modifier.fillMaxWidth().padding(horizontal = GUTTER),
            autoFocus = true, capitalize = false, keyboard = KeyboardType.Email, imeAction = ImeAction.Next,
            onSubmit = { runCatching { passwordFocus.requestFocus() } }, maxLength = 254,
        )
        Label("Password")
        Field(
            password, { password = it; error = null }, if (creating) "At least $MIN_PASSWORD characters" else "Your password",
            Modifier.fillMaxWidth().padding(horizontal = GUTTER).focusRequester(passwordFocus),
            capitalize = false, keyboard = KeyboardType.Password, secret = true, onSubmit = submit, maxLength = 128,
        )
        val message = error ?: notice
        if (message != null) {
            Txt(message, Type.secondary, if (error != null) c.dangerText else c.accentText, Modifier.padding(horizontal = GUTTER).padding(top = Space.m))
        }
        Box(
            Modifier.fillMaxWidth().padding(horizontal = GUTTER).padding(top = Space.xl).heightIn(min = 56.dp)
                .background(if (ready) c.accent else c.hairline)
                .tap(enabled = ready, pressedScale = 0.97f, label = if (creating) "Create account" else "Log in", onClick = submit),
            contentAlignment = Alignment.Center,
        ) {
            val label = when {
                busy -> if (creating) "CREATING…" else "LOGGING IN…"
                creating -> "CREATE ACCOUNT"
                else -> "LOG IN"
            }
            Txt(label, Type.nav, if (ready || busy) c.onAccent else c.inkMuted, unscaled = true)
        }
        Box(
            Modifier.fillMaxWidth().padding(top = Space.s).heightIn(min = 48.dp)
                .tap(enabled = !busy, label = "Switch") { creating = !creating; error = null; notice = null },
            contentAlignment = Alignment.Center,
        ) {
            Txt(if (creating) "Have an account? Log in" else "New to Doon? Create an account", Type.secondaryStrong, c.accentText)
        }
        Txt(
            "Your to-dos are encrypted with your password before they leave this device, so only your devices can read them. " +
                "If you forget the password, synced data can't be recovered.",
            Type.caption, c.inkMuted, Modifier.padding(horizontal = GUTTER).padding(top = Space.l, bottom = Space.xxl),
        )
    }
}

@Composable
private fun Label(text: String) {
    Txt(text.uppercase(), Type.label, colors.inkMuted, Modifier.padding(horizontal = GUTTER).padding(top = Space.xl, bottom = Space.s))
}

@Composable
fun AccountRows() {
    val email = Account.email
    if (email == null) {
        OptionRow("Log in", "Sync your to-dos, countdowns and habits across devices") { Nav.openSheet(SheetRoute.Account()) }
        OptionRow("Create account", "Free. Email and password only") { Nav.openSheet(SheetRoute.Account(create = true)) }
        return
    }
    val status = when {
        Account.syncing -> "Syncing…"
        Account.problem != null -> Account.problem
        Account.lastSynced > 0 -> "Synced at " + Dates.formatMillis(Account.lastSynced, "HH:mm")
        else -> "Waiting to sync"
    }
    val relog = Account.needsLogIn
    OptionRow(email, status, onClick = if (relog) ({ Nav.openSheet(SheetRoute.Account()) }) else null)
    OptionRow("Sync now") { Account.requestSync(pull = true) }
    OptionRow("Log out", "Your data stays on this device", destructive = true) {
        Dialogs.show(
            "Log out?",
            "Doon stops syncing. Everything already here stays on this device.",
            listOf(
                DialogAction("Log out", "destructive") {
                    Account.logOut()
                    Snack.show("Logged out")
                },
                DialogAction("Cancel", "cancel"),
            ),
        )
    }
}
