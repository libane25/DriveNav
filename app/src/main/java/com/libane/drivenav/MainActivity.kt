package com.libane.drivenav

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.mapbox.maps.MapView
import com.mapbox.maps.MapboxOptions
import com.mapbox.maps.Style

class MainActivity : ComponentActivity() {
    private val locationGranted = mutableStateOf(false)
    private val permissionLauncher = registerForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { results ->
        locationGranted.value =
            results[Manifest.permission.ACCESS_FINE_LOCATION] == true ||
            results[Manifest.permission.ACCESS_COARSE_LOCATION] == true
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        locationGranted.value = hasLocationPermission()
        val token = BuildConfig.MAPBOX_ACCESS_TOKEN
        if (token.isNotBlank()) MapboxOptions.accessToken = token

        setContent {
            MaterialTheme {
                DriveNavScreen(
                    tokenConfigured = token.isNotBlank(),
                    locationGranted = locationGranted.value,
                    onRequestLocation = {
                        permissionLauncher.launch(arrayOf(
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.ACCESS_COARSE_LOCATION
                        ))
                    }
                )
            }
        }
    }

    private fun hasLocationPermission(): Boolean =
        ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED ||
        ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
}

@Composable
private fun DriveNavScreen(
    tokenConfigured: Boolean,
    locationGranted: Boolean,
    onRequestLocation: () -> Unit
) {
    Box(Modifier.fillMaxSize().background(Color(0xFF101820))) {
        if (tokenConfigured) {
            AndroidView(
                modifier = Modifier.fillMaxSize(),
                factory = { context ->
                    MapView(context).also { it.mapboxMap.loadStyle(Style.MAPBOX_STREETS) }
                }
            )
        }
        Column(
            modifier = Modifier.align(Alignment.TopCenter).padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text("DriveNav", style = MaterialTheme.typography.headlineMedium, color = Color.White)
            Text(
                when {
                    !tokenConfigured -> "Add MAPBOX_ACCESS_TOKEN in local.properties to load the map."
                    !locationGranted -> "Map ready · location permission needed"
                    else -> "Map ready · location permission granted"
                },
                color = Color.White
            )
            if (!locationGranted) Button(onClick = onRequestLocation) { Text("Enable location") }
        }
    }
}
