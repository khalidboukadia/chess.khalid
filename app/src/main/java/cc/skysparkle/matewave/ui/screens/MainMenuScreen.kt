package cc.skysparkle.matewave.ui.screens

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import cc.skysparkle.matewave.R
import cc.skysparkle.matewave.ui.components.horizontalSafePadding
import cc.skysparkle.matewave.ui.components.wavePattern
import cc.skysparkle.matewave.ui.theme.ChessGreen
import cc.skysparkle.matewave.ui.theme.GlassShape
import cc.skysparkle.matewave.ui.theme.OnAccent
import cc.skysparkle.matewave.ui.theme.TabletMaxContentWidth
import cc.skysparkle.matewave.ui.theme.ink

/** The whole app: one game, two players facing each other across one phone. */
@Composable
fun MainMenuScreen(onPlay: () -> Unit, onLicenses: () -> Unit) {
    Box(
        modifier = Modifier.fillMaxSize().horizontalSafePadding(),
        contentAlignment = Alignment.TopCenter
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .widthIn(max = TabletMaxContentWidth)
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp, vertical = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Spacer(Modifier.weight(1f))
            Box(
                modifier = Modifier.size(72.dp).clip(CircleShape).background(ChessGreen),
                contentAlignment = Alignment.Center
            ) {
                Image(
                    painter = painterResource(R.drawable.logo_knight),
                    contentDescription = null,
                    modifier = Modifier.size(width = 32.dp, height = 46.dp)
                )
            }
            Spacer(Modifier.height(14.dp))
            Text(
                "matewave",
                color = ink,
                style = MaterialTheme.typography.headlineSmall.copy(fontSize = 22.sp, letterSpacing = (-0.4).sp)
            )
            Spacer(Modifier.height(28.dp))

            PlayCard(
                title = stringResource(R.string.mode_local_title),
                subtitle = stringResource(R.string.mode_local_subtitle),
                onClick = onPlay
            )

            Spacer(Modifier.weight(1f))
            Text(
                stringResource(R.string.licenses_title),
                color = ink.copy(alpha = 0.55f),
                style = MaterialTheme.typography.bodySmall,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .clip(GlassShape)
                    .clickable(onClick = onLicenses)
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            )
            Text(BUILD_LABEL, color = ink.copy(alpha = 0.35f), style = MaterialTheme.typography.labelSmall)
        }
    }
}

/** A tall card with a white piece on one side and a black one turned to face the other player. */
@Composable
private fun PlayCard(title: String, subtitle: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(230.dp)
            .clip(GlassShape)
            .background(ChessGreen)
            .wavePattern(OnAccent.copy(alpha = 0.16f))
            .clickable(onClick = onClick)
    ) {
        Image(
            painter = painterResource(R.drawable.piece_cburnett_black_king),
            contentDescription = null,
            modifier = Modifier.align(Alignment.TopEnd).padding(top = 10.dp, end = 12.dp).size(104.dp).rotate(180f)
        )
        Image(
            painter = painterResource(R.drawable.piece_cburnett_white_knight),
            contentDescription = null,
            modifier = Modifier.align(Alignment.BottomEnd).padding(bottom = 10.dp, end = 12.dp).size(104.dp)
        )
        Column(
            modifier = Modifier.align(Alignment.CenterStart).fillMaxWidth(0.62f).padding(start = 20.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                title,
                color = OnAccent,
                style = MaterialTheme.typography.headlineSmall.copy(fontSize = 24.sp, lineHeight = 30.sp)
            )
            Text(subtitle, color = OnAccent.copy(alpha = 0.7f), style = MaterialTheme.typography.bodyMedium)
        }
    }
}
