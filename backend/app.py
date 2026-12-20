
import os
import base64
import io
import numpy as np
import cv2
import tensorflow as tf
from PIL import Image
from flask import Flask, request, jsonify
from tensorflow.keras.applications.mobilenet_v2 import preprocess_input

app = Flask(__name__)

IMAGE_SIZE = 28
TL_SIZE = 96
NUM_CLASSES = 10
BLUE_LOWER = np.array([85, 30, 20])
BLUE_UPPER = np.array([140, 255, 230])
ARABIC_INDIC = str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")

# Load the models locally
MODELS = {
    'Custom CNN': tf.keras.models.load_model('arabic_indic_cnn.keras'),
    'MobileNetV2': tf.keras.models.load_model('mobilenetv2_transfer.keras'),
    'Augmented MobileNetV2': tf.keras.models.load_model('mobilenetv2_augmented.keras')
}

def resize_to_rgb(images):
    images = tf.image.resize(images, (TL_SIZE, TL_SIZE))
    return tf.image.grayscale_to_rgb(images).numpy()

def to_mobilenet_input(images):
    return preprocess_input(resize_to_rgb(images) * 255.0)

MODEL_PREPARE = {
    'Custom CNN': lambda x: x,
    'MobileNetV2': to_mobilenet_input,
    'Augmented MobileNetV2': resize_to_rgb
}

def detect_digit_boxes(rgb):
    image_height = rgb.shape[0]
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    mask = cv2.inRange(hsv, BLUE_LOWER, BLUE_UPPER)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, kernel, iterations=2)
    contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    components = []
    for contour in contours:
        x, y, w, h = cv2.boundingRect(contour)
        area = cv2.contourArea(contour)
        if h >= 6 and w >= 2 and area >= 3:
            components.append((x, y, w, h, area))
    if not components:
        return mask, []
    row_tolerance = max(18, int(image_height * 0.025))
    rows = []
    for component in sorted(components, key=lambda c: c[1] + c[3] / 2):
        center_y = component[1] + component[3] / 2
        for row in rows:
            row_center = np.mean([c[1] + c[3] / 2 for c in row])
            if abs(center_y - row_center) <= row_tolerance:
                row.append(component)
                break
        else:
            rows.append([component])
    main_row = max(rows, key=lambda row: sum(c[4] for c in row) * np.sqrt(len(row)))
    median_height = np.median([c[3] for c in main_row])
    main_row = sorted((c for c in main_row if c[3] >= max(6, median_height * 0.20)), key=lambda c: c[0])
    boxes = []
    for x, y, w, h in [c[:4] for c in main_row]:
        if boxes:
            px, py, pw, ph = boxes[-1]
            gap = x - (px + pw)
            overlap = max(0, min(py + ph, y + h) - max(py, y))
            if gap <= max(8, int(0.15 * max(ph, h))) and overlap / max(1, min(ph, h)) >= 0.25:
                top = min(py, y)
                boxes[-1] = (px, top, max(px + pw, x + w) - px, max(py + ph, y + h) - top)
                continue
        boxes.append((x, y, w, h))
    return mask, boxes

def box_to_digit_image(mask, box):
    mask_height, mask_width = mask.shape
    x, y, w, h = box
    margin_x, margin_y = max(2, int(w * 0.10)), max(2, int(h * 0.10))
    roi = mask[
        max(0, y - margin_y):min(mask_height, y + h + margin_y),
        max(0, x - margin_x):min(mask_width, x + w + margin_x),
    ]
    scale = 20.0 / max(roi.shape)
    new_width = max(1, int(roi.shape[1] * scale))
    new_height = max(1, int(roi.shape[0] * scale))
    roi = cv2.resize(roi, (new_width, new_height), interpolation=cv2.INTER_AREA)
    canvas = np.full((IMAGE_SIZE, IMAGE_SIZE), 255, dtype=np.uint8)
    offset_x = (IMAGE_SIZE - new_width) // 2
    offset_y = (IMAGE_SIZE - new_height) // 2
    canvas[offset_y:offset_y + new_height, offset_x:offset_x + new_width] = 255 - roi
    return canvas

@app.route('/predict', methods=['POST'])
def predict():
    data = request.get_json()
    if not data or 'image' not in data:
        return jsonify({'error': 'No image provided'}), 400
    
    model_name = data.get('model_name', 'Augmented MobileNetV2')
    if model_name not in MODELS:
        return jsonify({'error': 'Invalid model selection'}), 400
        
    # Decode base64 image
    image_bytes = base64.b64decode(data['image'])
    image = Image.open(io.BytesIO(image_bytes)).convert('RGB')
    rgb = np.array(image)
    
    mask, boxes = detect_digit_boxes(rgb)
    if not boxes:
        return jsonify({'error': 'No blue digits detected.'}), 200

    batch = np.array([box_to_digit_image(mask, box) for box in boxes], dtype='float32') / 255.0
    batch = batch.reshape(-1, IMAGE_SIZE, IMAGE_SIZE, 1)

    model = MODELS[model_name]
    prepare = MODEL_PREPARE[model_name]
    probabilities = model.predict(prepare(batch), verbose=0)
    predictions = probabilities.argmax(axis=1)

    number = "".join(str(int(d)) for d in predictions)
    arabic_number = number.translate(ARABIC_INDIC)
    confidence = float(probabilities.max(axis=1).mean())

    # Draw bounding boxes and text on image
    annotated = rgb.copy()
    for (x, y, w, h), digit in zip(boxes, predictions):
        cv2.rectangle(annotated, (x, y), (x + w, y + h), (0, 255, 0), 2)
        cv2.putText(annotated, str(int(digit)), (x, max(20, y - 5)),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 0, 0), 2)
    
    # Convert annotated image back to base64
    is_success, buffer = cv2.imencode(".jpg", cv2.cvtColor(annotated, cv2.COLOR_RGB2BGR))
    annotated_base64 = base64.b64encode(buffer).decode('utf-8')

    return jsonify({
        'digits_detected': len(boxes),
        'predicted_english': number,
        'predicted_arabic': arabic_number,
        'confidence': f"{confidence:.2%}",
        'annotated_image': annotated_base64
    })

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000)
