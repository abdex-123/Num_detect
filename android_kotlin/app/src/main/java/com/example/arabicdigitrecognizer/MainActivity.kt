
package com.example.arabicdigitrecognizer

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import android.util.Base64
import android.view.View
import android.widget.*
import androidx.appcompat.app.AppCompatActivity
import okhttp3.*
import okhttp3.MediaType.Companion.toMediaTypeOrNull
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.IOException

class MainActivity : AppCompatActivity() {

    private lateinit var btnCamera: Button
    private lateinit var btnGallery: Button
    private lateinit var btnRecognize: Button
    private lateinit var imgPreview: ImageView
    private lateinit var spinnerModel: Spinner
    private lateinit var progressBar: ProgressBar
    private lateinit var layoutResults: View
    private lateinit var txtEnglish: TextView
    private lateinit var txtArabic: TextView
    private lateinit var txtConfidence: TextView

    private var selectedBitmap: Bitmap? = null
    private val client = OkHttpClient()
    
    // Change this to your live server IP or Ngrok domain
    private val apiURL = "http://YOUR_API_IP_OR_DOMAIN:5000/predict"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        btnCamera = findViewById(R.id.btnCamera)
        btnGallery = findViewById(R.id.btnGallery)
        btnRecognize = findViewById(R.id.btnRecognize)
        imgPreview = findViewById(R.id.imgPreview)
        spinnerModel = findViewById(R.id.spinnerModel)
        progressBar = findViewById(R.id.progressBar)
        layoutResults = findViewById(R.id.layoutResults)
        txtEnglish = findViewById(R.id.txtEnglish)
        txtArabic = findViewById(R.id.txtArabic)
        txtConfidence = findViewById(R.id.txtConfidence)

        val models = arrayOf("Augmented MobileNetV2", "MobileNetV2", "Custom CNN")
        spinnerModel.adapter = ArrayAdapter(this, android.R.layout.simple_spinner_dropdown_item, models)

        btnCamera.setOnClickListener { 
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            startActivityForResult(intent, 100)
        }

        btnGallery.setOnClickListener { 
            val intent = Intent(Intent.ACTION_PICK, MediaStore.Images.Media.EXTERNAL_CONTENT_URI)
            startActivityForResult(intent, 200)
        }

        btnRecognize.setOnClickListener { 
            sendImageToAPI()
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (resultCode == Activity.RESULT_OK) {
            layoutResults.visibility = View.GONE
            if (requestCode == 100 && data != null) {
                selectedBitmap = data.extras?.get("data") as Bitmap
                imgPreview.setImageBitmap(selectedBitmap)
                btnRecognize.visibility = View.VISIBLE
            } else if (requestCode == 200 && data != null) {
                val imageUri: Uri? = data.data
                val inputStream = contentResolver.openInputStream(imageUri!!)
                selectedBitmap = BitmapFactory.decodeStream(inputStream)
                imgPreview.setImageBitmap(selectedBitmap)
                btnRecognize.visibility = View.VISIBLE
            }
        }
    }

    private fun sendImageToAPI() {
        if (selectedBitmap == null) return

        progressBar.visibility = View.VISIBLE
        btnRecognize.visibility = View.GONE

        val byteArrayOutputStream = ByteArrayOutputStream()
        selectedBitmap!!.compress(Bitmap.CompressFormat.JPEG, 90, byteArrayOutputStream)
        val base64Image = Base64.encodeToString(byteArrayOutputStream.toByteArray(), Base64.DEFAULT)

        val json = JSONObject().apply {
            put("image", base64Image)
            put("model_name", spinnerModel.selectedItem.toString())
        }

        val requestBody = json.toString().toRequestBody("application/json; charset=utf-8".toMediaTypeOrNull())
        val request = Request.Builder().url(apiURL).post(requestBody).build()

        client.newCall(request).enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) {
                runOnUiThread {
                    progressBar.visibility = View.GONE
                    btnRecognize.visibility = View.VISIBLE
                    Toast.makeText(this@MainActivity, "Failed to connect to backend", Toast.LENGTH_SHORT).show()
                }
            }

            override fun onResponse(call: Call, response: Response) {
                val bodyString = response.body?.string()
                runOnUiThread {
                    progressBar.visibility = View.GONE
                    if (response.isSuccessful && bodyString != null) {
                        val resp = JSONObject(bodyString)
                        if (resp.has("error")) {
                            Toast.makeText(this@MainActivity, resp.getString("error"), Toast.LENGTH_LONG).show()
                            btnRecognize.visibility = View.VISIBLE
                        } else {
                            txtEnglish.text = "English: " + resp.getString("predicted_english")
                            txtArabic.text = "Arabic-Indic: " + resp.getString("predicted_arabic")
                            txtConfidence.text = "Confidence: " + resp.getString("confidence")
                            
                            val annotBytes = Base64.decode(resp.getString("annotated_image"), Base64.DEFAULT)
                            val annotBitmap = BitmapFactory.decodeByteArray(annotBytes, 0, annotBytes.size)
                            imgPreview.setImageBitmap(annotBitmap)
                            
                            layoutResults.visibility = View.VISIBLE
                        }
                    } else {
                        Toast.makeText(this@MainActivity, "Server error", Toast.LENGTH_SHORT).show()
                        btnRecognize.visibility = View.VISIBLE
                    }
                }
            }
        })
    }
}
