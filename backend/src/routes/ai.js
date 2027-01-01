import express, { Router } from 'express';
import config from '../config.js';
import { query } from '../db.js';
import { AppError } from '../errors.js';
import { requireAuth, requireRole } from '../middleware/auth.js';
import { rateLimit } from '../middleware/rateLimit.js';

const router = Router();
const IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
const imageBody = express.raw({
  type: () => true,
  limit: '5mb',
});
const REQUEST_TIMEOUT_MS = 90_000;
const VEHICLE_LABELS = ['بيك أب صغير', 'ربع نقل', 'جامبو', 'نقل تقيل'];
const VEHICLE_TYPE_CODES = ['small_pickup', 'quarter_truck', 'jumbo', 'heavy_truck'];
const analyzeLimit = rateLimit({
  minutes: 1,
  max: 10,
  key: (req) => `cargo-image:${req.user.id}`,
});

router.use(requireAuth, requireRole('customer'));

router.post('/cargo/analyze', analyzeLimit, imageBody, async (req, res) => {
  const contentType = req.get('content-type')?.split(';')[0].trim().toLowerCase();
  if (!IMAGE_TYPES.includes(contentType)) {
    throw new AppError(415, 'UNSUPPORTED_IMAGE', 'Use a JPEG, PNG, or WebP image.');
  }
  if (!Buffer.isBuffer(req.body) || req.body.length === 0) {
    throw new AppError(400, 'INVALID_IMAGE', 'Upload a non-empty image.');
  }
  if (!config.geminiApiKey) {
    throw new AppError(503, 'AI_NOT_CONFIGURED', 'Cargo image analysis is not configured.');
  }

  const { rows: categories } = await query(
    'SELECT code, name_ar FROM cargo_categories WHERE is_active ORDER BY sort_order, id',
  );
  const categoryCodes = categories.map((category) => category.code);

  const prompt = `حلل صورة الشحنة واكتشف العناصر الظاهرة التي يمكن نقلها.
- أرجع كل عنصر مختلف مرة واحدة، واستخدم quantity للعناصر المتشابهة.
- لا تخترع عناصر أو أبعاداً؛ استخدم null للقيم التي لا يمكن تقديرها.
- اكتب أسماء العناصر والخامة بالعربية.
- افحص النصوص والأرقام الظاهرة على العبوة أو ملصق المنتج: اسم الموديل والمقاسات. انقل الأرقام المقروءة بدقة، وحوّل البوصة إلى سم عند الحاجة. ميّز بين مقاس المنتج ومقاس صندوق التعبئة، ولا تدّعِ البحث في الإنترنت أو معرفة مواصفات غير ظاهرة.
- قدّر لكل عنصر أبعاده الحالية بالسنتيمتر ووزنه الأدنى والأعلى بالكيلوجرام.
- حدّد is_disassemblable بقيمة true فقط إذا كانت طريقة الفك واضحة من الصورة، وfalse إذا كان العنصر غير قابل للفك بوضوح، واستخدم null عند الشك.
- إذا كان قابلاً للفك، قدّر في disassembled_dimensions_cm أبعاد أكبر قطعة منفردة بعد الفك، وليس حجم الحمولة كلها. لا تخترع أبعاداً؛ استخدم null للأبعاد غير المعروفة.
- قدّر packed_dimensions_cm كصندوق افتراضي يشمل القطعة أو كل أجزاء المنتج بعد فكها ورصها داخل سيارة بطريقة عملية؛ اسمح بتدوير القطع وتكديس المسطح منها، واحسب الفراغات المعقولة. لا تجمع الأطوال حسابياً ولا تجعل الصندوق أصغر من أكبر قطعة.
- packed_space_m3 هو مدى حجم المساحة التي يشغلها عنصر واحد بعد الرص، شامل الفراغات بين القطع. اكتب min وmax منطقيين؛ quantity تستخدم لحساب المساحة الكلية.
- اكتب packing_note بالعربية لشرح طريقة الرص والافتراضات. dimension_source يكون packaging_or_product_label إذا كانت المقاسات الأساسية مقروءة على العبوة/المنتج، visual_estimate إذا كان بصرياً فقط، mixed إذا استخدمت المقاسات المقروءة مع تقدير بصري للرص، وunknown إذا تعذر التقدير. انسخ نص الموديل أو المقاسات المقروءة في visible_product_reference، وإلا اتركه فارغاً.
- اختر نوعاً واحداً للشحنة كلها في recommended_vehicle_type_code، بناءً على مجموع الأوزان والحجم والأبعاد بعد الفك عند توفرها. اختر أصغر مركبة تستوعب الشحنة بأمان:
  small_pickup (بيك أب صغير: 1000 كجم، 4 م³، صندوق 1.8×1.4×1.2 م)
  quarter_truck (ربع نقل: 1500 كجم، 6 م³، صندوق 2.5×1.6×1.5 م)
  jumbo (جامبو: 4000 كجم، 18 م³، صندوق 4.2×2×2 م)
  heavy_truck (نقل تقيل: 10000 كجم، 40 م³، صندوق 6.5×2.4×2.4 م).
- استخدم الحد الأعلى من الوزن والمساحة عند اختيار المركبة، واترك هامشاً واقعياً لفراغات التحميل. لا تختر مركبة أصغر إذا لم تتسع أبعاد الصندوق للحمولة المكدسة.
- suitable_vehicle_type لكل عنصر يكون اسماً عربياً من القائمة: ${VEHICLE_LABELS.join('، ')}.
- confidence رقم من 0 إلى 1، والتقديرات البصرية غير مؤكدة.
- اختر في recommended_cargo_category_code نوعاً واحداً للشحنة كلها من القائمة التالية، حسب طبيعة العناصر. إذا كانت الشحنة مختلطة اختر النوع الذي يشغل أكبر مساحة، واستخدم other فقط إذا كان موجوداً في القائمة ولم يناسبها أي نوع آخر:
${categories.map((category) => `  ${category.code} (${category.name_ar})`).join('\n')}
- أرجع JSON فقط وفق المخطط المحدد.`;

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);
  let upstream;
  try {
    const url = new URL(
      `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(config.geminiModel)}:generateContent`,
    );
    upstream = await fetch(url, {
      method: 'POST',
      signal: controller.signal,
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': config.geminiApiKey },
      body: JSON.stringify({
        contents: [{
          parts: [
            { text: prompt },
            {
              inline_data: {
                mime_type: contentType,
                data: req.body.toString('base64'),
              },
            },
          ],
        }],
        generationConfig: {
          temperature: 0.2,
          maxOutputTokens: 8192,
          responseMimeType: 'application/json',
          responseSchema: {
            type: 'OBJECT',
            properties: {
              recommended_vehicle_type_code: {
                type: 'STRING',
                enum: VEHICLE_TYPE_CODES,
              },
              recommended_cargo_category_code: {
                type: 'STRING',
                enum: categoryCodes,
              },
              products: {
                type: 'ARRAY',
                items: {
                  type: 'OBJECT',
                  properties: {
                    item_name: { type: 'STRING' },
                    quantity: { type: 'INTEGER' },
                    suitable_vehicle_type: { type: 'STRING', enum: VEHICLE_LABELS },
                    is_disassemblable: { type: 'BOOLEAN', nullable: true },
                    dimensions_cm: {
                      type: 'OBJECT',
                      properties: {
                        length: { type: 'NUMBER', nullable: true },
                        width: { type: 'NUMBER', nullable: true },
                        height: { type: 'NUMBER', nullable: true },
                      },
                      required: ['length', 'width', 'height'],
                    },
                    disassembled_dimensions_cm: {
                      type: 'OBJECT',
                      properties: {
                        length: { type: 'NUMBER', nullable: true },
                        width: { type: 'NUMBER', nullable: true },
                        height: { type: 'NUMBER', nullable: true },
                      },
                      required: ['length', 'width', 'height'],
                    },
                    packed_dimensions_cm: {
                      type: 'OBJECT',
                      properties: {
                        length: { type: 'NUMBER', nullable: true },
                        width: { type: 'NUMBER', nullable: true },
                        height: { type: 'NUMBER', nullable: true },
                      },
                      required: ['length', 'width', 'height'],
                    },
                    packed_space_m3: {
                      type: 'OBJECT',
                      properties: {
                        min: { type: 'NUMBER', nullable: true },
                        max: { type: 'NUMBER', nullable: true },
                      },
                      required: ['min', 'max'],
                    },
                    dimension_source: {
                      type: 'STRING',
                      enum: [
                        'packaging_or_product_label',
                        'visual_estimate',
                        'mixed',
                        'unknown',
                      ],
                    },
                    visible_product_reference: { type: 'STRING' },
                    packing_note: { type: 'STRING' },
                    estimated_weight_kg: {
                      type: 'OBJECT',
                      properties: {
                        min: { type: 'NUMBER', nullable: true },
                        max: { type: 'NUMBER', nullable: true },
                      },
                      required: ['min', 'max'],
                    },
                    material: { type: 'STRING' },
                    confidence: { type: 'NUMBER' },
                  },
                  required: [
                    'item_name',
                    'quantity',
                    'suitable_vehicle_type',
                    'is_disassemblable',
                    'dimensions_cm',
                    'disassembled_dimensions_cm',
                    'packed_dimensions_cm',
                    'packed_space_m3',
                    'dimension_source',
                    'visible_product_reference',
                    'packing_note',
                    'estimated_weight_kg',
                    'material',
                    'confidence',
                  ],
                },
              },
            },
            required: ['recommended_vehicle_type_code', 'recommended_cargo_category_code', 'products'],
          },
        },
      }),
    });
  } catch (error) {
    if (error.name === 'AbortError') {
      throw new AppError(504, 'AI_TIMEOUT', 'Image analysis timed out. Please try again.');
    }
    console.error('Gemini image analysis request failed.');
    throw new AppError(502, 'AI_PROVIDER_UNAVAILABLE', 'Image analysis is temporarily unavailable.');
  } finally {
    clearTimeout(timeout);
  }

  let payload;
  try {
    payload = await upstream.json();
  } catch (error) {
    console.error('Gemini returned an invalid response:', error);
    throw new AppError(502, 'AI_INVALID_RESPONSE', 'Image analysis returned an invalid response.');
  }
  if (!upstream.ok) {
    console.error(`Gemini image analysis failed with status ${upstream.status}.`);
    throw new AppError(502, 'AI_PROVIDER_ERROR', 'Image analysis could not be completed.');
  }

  const text = payload?.candidates?.[0]?.content?.parts
    ?.map((part) => part.text || '')
    .join('');
  let result;
  try {
    result = JSON.parse(text || '');
  } catch {
    throw new AppError(502, 'AI_INVALID_RESPONSE', 'Image analysis did not return valid JSON.');
  }
  if (!result || typeof result !== 'object' ||
      !Array.isArray(result.products) || result.products.length === 0) {
    throw new AppError(422, 'NO_CARGO_DETECTED', 'No cargo items were clearly detected in this image.');
  }
  if (!VEHICLE_TYPE_CODES.includes(result.recommended_vehicle_type_code)) {
    throw new AppError(502, 'AI_INVALID_RESPONSE', 'Image analysis returned an invalid vehicle recommendation.');
  }

  res.json({
    products: result.products,
    recommended_vehicle_type_code: result.recommended_vehicle_type_code,
    recommended_cargo_category_code: categoryCodes.includes(result.recommended_cargo_category_code)
      ? result.recommended_cargo_category_code
      : null,
  });
});

export default router;
