@tool
@icon("res://addons/udim_texture/icons/udim_material.svg")
class_name UDIMMaterial
extends ShaderMaterial
## Материал для мешей с UDIM-развёрткой (Godot 4.7) и обычных мешей.
##
## Каждая карта (albedo, roughness, metallic, normal, emission, ao, opacity, height)
## задаётся отдельным [UDIMTextureSet]. Номер тайла выбирается по целой части UV:
## UV.x = 0..1 — тайл 1001, 1..2 — 1002 и т.д.
##
## Режимы, повторяющие шаблоны Substance Painter:
## [b]ASM - PBR Metallic Roughness[/b] — [member udim_mode] включён, прозрачность
## выключена; [b]pbr-metal-rough-with-alpha-blending[/b] — [member alpha_mode] = Blend,
## Opacity берётся из альфы BaseColor и/или отдельной карты Opacity.
## По умолчанию [member alpha_mode] = Авто: режим выбирается по содержимому карт,
## поэтому материал работает с любым мешем, включая поверхности, где прозрачна
## только часть пикселей (стекло в двери). [member cull_mode] по умолчанию
## двусторонний — как во вьюпорте Painter, меши без толщины не дают дырок.
## Для обычной модели (UV в 0..1, без UDIM) выключи [member udim_mode].
##
## Шейдер генерируется автоматически под конкретный набор тайлов (по одному
## сэмплеру на тайл), поэтому материал корректно сохраняется в .tres и
## загружается без пересборки.
##
## Быстрый старт: перетащи PNG-файлы в поле [b]Png Textures[/b] — карты и тайлы
## разложатся сами (слот по слову в имени, номер тайла по #### в имени).
## Второй способ: укажи [member import_folder] и нажми [b]Собрать материал из папки[/b].

## Ключевые слова в именах файлов -> слот материала. Порядок: от длинных к коротким.
const MAP_KEYWORDS := {
	"albedo": ["basecolor", "base_color", "albedo", "diffuse", "colour", "color"],
	"roughness": ["roughness", "rough"],
	"metallic": ["metallic", "metalness", "metal"],
	"normal": ["normalmap", "normal", "nrm"],
	"emission": ["emissive", "emission", "emit"],
	"ao": ["ambientocclusion", "ambient_occlusion", "occlusion", "ao"],
	"opacity": ["opacitymap", "opacity_map", "opacity", "transparency", "transparent", "alpha"],
	"height": ["heightmap", "height_map", "height", "displacement", "disp", "parallax", "bump"],
	"packed": ["occlusionroughnessmetallic", "ormmap", "packed", "rma", "mra", "orm"],
}

const SLOTS := ["albedo", "roughness", "metallic", "normal", "emission", "ao", "opacity", "height", "packed"]

## Канал упакованной карты (ORM и подобные): какой компонент брать для карты.
enum Channel {
	R, ## Красный канал.
	G, ## Зелёный канал.
	B, ## Синий канал.
	A, ## Альфа-канал.
	NONE, ## Не брать из упакованной карты.
}

## Слоты, к которым применяется sRGB-преобразование.
const SRGB_SLOTS := ["albedo", "emission"]

## Предупреждать, если тайлов в одной карте больше этого числа (много сэмплеров в шейдере).
const WARN_TILES_PER_SET := 32

## Размер уменьшенной копии текстуры для анализа прозрачности (пикселей по стороне).
const ALPHA_PROBE_SIZE := 64

## Как обрабатывается прозрачность (совместимо с шаблонами Substance Painter).
enum AlphaMode {
	OPAQUE, ## Альфа игнорируется, материал непрозрачный.
	SCISSOR, ## Жёсткий порог: пиксели ниже alpha_scissor отбрасываются (непрозрачный проход).
	BLEND, ## Полупрозрачность через ALPHA, как pbr-metal-rough-with-alpha-blending.
	AUTO, ## По содержимому карт: есть полупрозрачные пиксели — Blend, только 0/1 — Scissor, иначе Opaque.
}

## Отсечение граней. Двусторонний режим нужен для мешей-«скорлупок» без толщины,
## у которых нормали только с одной стороны (как вьюпорт Substance Painter).
enum CullMode {
	CULL_BACK, ## Отсекать задние грани (обычное поведение Godot).
	CULL_FRONT, ## Отсекать передние грани.
	CULL_DISABLED, ## Двусторонний: видны обе стороны, нормали задних граней переворачиваются.
}

@export_group("PNG текстуры")
## Перетащи сюда PNG-файлы прямо из FileSystem (можно сразу несколько).
## Слот карты определяется по слову в имени файла (BaseColor, Roughness, Normal,
## Height, AO, Emission…), номер тайла — по четырём цифрам (1001, 1002…).
## Если цифр нет, файл считается тайлом 1001.
## Список не сохраняется в .tres: он только раскладывает текстуры по слотам.
@export var png_textures: Array[Texture2D] = []:
	set(value):
		png_textures = value
		if Engine.is_editor_hint() and not value.is_empty():
			# Раскладку откладываем на следующий кадр: сеттер вызывается посреди
			# drag&drop в инспекторе, и пересборка шейдера прямо здесь подвешивает
			# редактор (несколько компиляций подряд на каждый брошенный файл).
			_queue_sort()
## Кнопка: разложить PNG из поля выше по слотам заново.
@export_tool_button("Разложить PNG по слотам", "Reload") var _sort_png_action: Callable = sort_textures

@export_group("UDIM карты")
@export var albedo_tiles: UDIMTextureSet = null:
	set(value):
		albedo_tiles = _bind_slot(albedo_tiles, value)
		_refresh()
@export var roughness_tiles: UDIMTextureSet = null:
	set(value):
		roughness_tiles = _bind_slot(roughness_tiles, value)
		_refresh()
@export var metallic_tiles: UDIMTextureSet = null:
	set(value):
		metallic_tiles = _bind_slot(metallic_tiles, value)
		_refresh()
@export var normal_tiles: UDIMTextureSet = null:
	set(value):
		normal_tiles = _bind_slot(normal_tiles, value)
		_refresh()
@export var emission_tiles: UDIMTextureSet = null:
	set(value):
		emission_tiles = _bind_slot(emission_tiles, value)
		# Эмиссивная карта сама должна светиться: если цвет ещё чёрный
		# (значение по умолчанию), поднимаем его до белого — как в Substance Painter,
		# где Emissive-карта задаёт свечение без отдельного множителя.
		if emission_tiles != null and emission_tiles.has_tiles() and emission_color.is_equal_approx(Color.BLACK):
			emission_color = Color.WHITE
		_refresh()
@export var ao_tiles: UDIMTextureSet = null:
	set(value):
		ao_tiles = _bind_slot(ao_tiles, value)
		_refresh()
@export var opacity_tiles: UDIMTextureSet = null:
	set(value):
		opacity_tiles = _bind_slot(opacity_tiles, value)
		_refresh()
@export var height_tiles: UDIMTextureSet = null:
	set(value):
		height_tiles = _bind_slot(height_tiles, value)
		_refresh()

@export_group("Упакованная карта (ORM)")
## Одна текстура, в каналах которой лежат AO / Roughness / Metallic — как пресет
## [b]Godot[/b] в Substance Painter: ORM = R:AO, G:Roughness, B:Metallic.
## Работает и с UDIM-тайлами, и с обычной текстурой; каналы можно переназначить.
## Отдельные карты приоритетнее: если слот Roughness/Metallic/AO заполнен,
## берётся он, а не канал упакованной карты.
@export var packed_tiles: UDIMTextureSet = null:
	set(value):
		packed_tiles = _bind_slot(packed_tiles, value)
		_refresh()
@export_enum("R", "G", "B", "A", "Не использовать") var packed_ao_channel: int = Channel.R:
	set(value):
		packed_ao_channel = value
		_refresh()
@export_enum("R", "G", "B", "A", "Не использовать") var packed_roughness_channel: int = Channel.G:
	set(value):
		packed_roughness_channel = value
		_refresh()
@export_enum("R", "G", "B", "A", "Не использовать") var packed_metallic_channel: int = Channel.B:
	set(value):
		packed_metallic_channel = value
		_refresh()

@export_group("Режим UV")
## UDIM: тайл выбирается по целой части UV (1001, 1002…), UV модели выходят за 0..1.
## Выключи для обычной модели: текстуры сэмплируются напрямую по UV 0..1 с повтором,
## берётся тайл 1001 (или младший из назначенных).
@export var udim_mode: bool = true:
	set(value):
		udim_mode = value
		_refresh()

@export_group("Прозрачность (Opacity)")
## [b]Авто[/b] — режим выбирается по содержимому карт: если в альфе BaseColor или
## в карте Opacity есть полупрозрачные пиксели, включается Blend с depth-prepass
## (непрозрачные части того же материала корректно перекрывают друг друга);
## если только 0/1 — Scissor; если прозрачности нет — материал непрозрачный.
## Режимы можно задать вручную: Непрозрачный / Scissor / Blend.
@export_enum("Непрозрачный", "Scissor: жёсткий порог", "Blend: полупрозрачность", "Авто (по картам)") var alpha_mode: int = AlphaMode.AUTO:
	set(value):
		alpha_mode = value
		_refresh()
## Порог для режима Scissor: пиксели с итоговой альфой ниже значения отбрасываются.
@export_range(0.0, 1.0) var alpha_scissor: float = 0.5:
	set(value):
		alpha_scissor = value
		_refresh()

@export_group("Импорт из папки")
## Путь к папке с файлами name.1001.png, name.1002.png, ... Вписывается руками,
## например res://textures (или выбери кнопкой [b]Выбрать папку[/b]).
@export var import_folder: String = ""
## Фильтр по началу имени: например "Zvenevoi_UV7_Character_".
@export var import_prefix: String = ""
## Кнопка: выбрать папку с тайлами в диалоге.
@export_tool_button("Выбрать папку", "Folder") var _pick_folder_action: Callable = pick_folder
## Кнопка: разложить файлы папки по слотам материала.
@export_tool_button("Собрать материал из папки", "Reload") var _import_action: Callable = scan_folder

@export_group("Основное")
@export var albedo_color: Color = Color.WHITE:
	set(value):
		albedo_color = value
		_refresh()
@export_range(0.0, 1.0) var metallic: float = 1.0:
	set(value):
		metallic = value
		_refresh()
@export_range(0.0, 1.0) var roughness: float = 1.0:
	set(value):
		roughness = value
		_refresh()
@export_range(0.0, 1.0) var specular: float = 0.5:
	set(value):
		specular = value
		_refresh()

@export_group("Нормали")
@export_range(0.0, 2.0) var normal_strength: float = 1.0:
	set(value):
		normal_strength = value
		_refresh()
@export var normal_flip_y: bool = false:
	set(value):
		normal_flip_y = value
		_refresh()

@export_group("Эмиссия")
@export var emission_color: Color = Color.BLACK:
	set(value):
		emission_color = value
		_refresh()
@export_range(0.0, 32.0) var emission_energy: float = 1.0:
	set(value):
		emission_energy = value
		_refresh()

@export_group("AO")
@export_range(0.0, 1.0) var ao_strength: float = 1.0:
	set(value):
		ao_strength = value
		_refresh()

@export_group("Height (параллакс)")
## Смещение в UV на единицу высоты. 0 — выключить параллакс.
@export_range(0.0, 0.5) var height_scale: float = 0.03:
	set(value):
		height_scale = value
		_refresh()
## Количество шагов луча параллакса (1 — быстро и грубо, 8 — точно; больше шагов — точнее на скользящих углах).
@export_range(1, 32) var height_steps: int = 8:
	set(value):
		height_steps = value
		_refresh()
## Значение Height-карты, соответствующее плоскости меша (0.5 — типовая запись, 0 — если чёрный = база).
@export_range(0.0, 1.0) var height_base: float = 0.5:
	set(value):
		height_base = value
		_refresh()
## Инвертировать Height-карту (если белое должно быть впадиной).
@export var height_flip: bool = false:
	set(value):
		height_flip = value
		_refresh()

@export_group("Геометрия")
## Отсечение граней. По умолчанию [b]Двусторонний[/b] — как вьюпорт Substance Painter:
## универсально для любого меша, включая «скорлупки» без толщины и односторонние
## квады (стёкла, листья, декали). Если нужна максимальная производительность
## на закрытой геометрии, переключи на [b]Отсекать задние[/b].
## В двустороннем режиме нормали задних граней переворачиваются,
## иначе внутренняя сторона была бы чёрной.
@export_enum("Отсекать задние (обычно)", "Отсекать передние", "Двусторонний (без отсечения)") var cull_mode: int = CullMode.CULL_DISABLED:
	set(value):
		cull_mode = value
		_refresh()

@export_group("Прочее")
@export var use_vertex_color: bool = false:
	set(value):
		use_vertex_color = value
		_refresh()

var _code := ""
var _used_params: Array[String] = []
var _alpha_probe_key := ""
var _alpha_probe_mode := AlphaMode.OPAQUE
## Результат последнего удачного анализа карт для режима AUTO. Хранится в .tres:
## в собранной игре get_image() может быть недоступен, и прозрачность не должна
## из-за этого превращаться в непрозрачность.
@export_storage var _auto_alpha_mode: int = AlphaMode.OPAQUE

var _sort_queued := false
var _sorting := false
var _suspend_refresh := false


func _init() -> void:
	_refresh()


## Отложенная раскладка PNG: несколько срабатываний сеттера подряд схлопываются в одну.
func _queue_sort() -> void:
	if _sort_queued or _sorting:
		return
	_sort_queued = true
	sort_textures.call_deferred()


func _validate_property(property: Dictionary) -> void:
	# Список PNG — только помощник drag&drop: в .tres его не пишем,
	# иначе он дублирует уже разложенные тайлы в слотах.
	if property.name == "png_textures":
		property.usage = PROPERTY_USAGE_EDITOR


## Пересобирает шейдер (если изменился набор тайлов) и параметры материала.
func _refresh() -> void:
	if _suspend_refresh:
		return
	var code := _build_code()
	if code != _code:
		_code = code
		var generated := Shader.new()
		generated.code = code
		shader = generated
	_apply_params()


func _bind_slot(old: UDIMTextureSet, new_value: UDIMTextureSet) -> UDIMTextureSet:
	if old == new_value:
		return old
	if old != null and old.changed.is_connected(_on_tiles_changed):
		old.changed.disconnect(_on_tiles_changed)
	if new_value != null and not new_value.changed.is_connected(_on_tiles_changed):
		new_value.changed.connect(_on_tiles_changed)
	return new_value


func _on_tiles_changed() -> void:
	_refresh()


func _tiles_of(slot: String) -> UDIMTextureSet:
	return get(slot + "_tiles")


## Режим прозрачности с учётом AUTO: реальный режим, который попадёт в шейдер.
func _resolved_alpha_mode() -> int:
	if alpha_mode != AlphaMode.AUTO:
		return alpha_mode
	# Полупрозрачный цвет материала сразу требует Blend, без анализа текстур.
	if albedo_color.a < 0.99:
		return AlphaMode.BLEND

	var key := _alpha_probe_signature()
	if key != _alpha_probe_key:
		_alpha_probe_key = key
		var albedo_kind := _probe_slot_alpha("albedo", true)
		var opacity_kind := _probe_slot_alpha("opacity", false)
		var kind := -1
		if albedo_kind >= 0 or opacity_kind >= 0:
			kind = maxi(maxi(albedo_kind, opacity_kind), 0)
		if kind >= 0:
			var resolved := AlphaMode.OPAQUE
			if kind >= 2:
				resolved = AlphaMode.BLEND
			elif kind == 1:
				resolved = AlphaMode.SCISSOR
			if resolved != _auto_alpha_mode:
				_auto_alpha_mode = resolved
				# Ресурс должен пометиться изменённым, иначе редактор не сохранит
				# вычисленный режим в .tres и в игре прозрачность потеряется.
				emit_changed()
		_alpha_probe_mode = _auto_alpha_mode
	return _alpha_probe_mode


## Подпись набора текстур, влияющих на прозрачность: при её изменении проба пересчитывается.
func _alpha_probe_signature() -> String:
	var parts: Array[String] = []
	for slot in ["albedo", "opacity"]:
		var set_res: UDIMTextureSet = _tiles_of(slot)
		if set_res == null or not set_res.has_tiles():
			continue
		var found := set_res.get_tiles()
		var ids := found.keys()
		ids.sort()
		for id in ids:
			var tex: Texture2D = found[id]
			parts.append("%s_%d=%d" % [slot, int(id), tex.get_instance_id() if tex != null else 0])
	return ",".join(parts)


## Прозрачность всего слота (все тайлы): берём худший случай из тайлов.
## -1 — карты есть, но прочитать их не удалось (в собранной игре бывает).
func _probe_slot_alpha(slot: String, use_alpha: bool) -> int:
	var set_res: UDIMTextureSet = _tiles_of(slot)
	if set_res == null or not set_res.has_tiles():
		return 0
	var found := set_res.get_tiles()
	var worst := -1
	for id in found.keys():
		var kind := _probe_texture_alpha(found[id], use_alpha)
		if kind < 0:
			continue
		worst = maxi(worst, kind)
		if worst >= 2:
			break
	return worst


## Классификация прозрачности текстуры:
## -1 — изображение недоступно, 0 — прозрачности нет, 1 — только 0/1 (жёсткая маска),
## 2 — есть полупрозрачные пиксели.
## Для BaseColor смотрится альфа-канал, для Opacity-карты — красный (маска серым).
static func _probe_texture_alpha(tex: Texture2D, use_alpha: bool) -> int:
	if tex == null:
		return 0
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return -1
	img = img.duplicate()
	# Текстуры с VRAM-сжатием (S3TC/BPTC/ETC2/ASTC) возвращают сжатый Image:
	# его нельзя ни resize(), ни convert(), ни get_pixel() — сначала распаковываем.
	if img.is_compressed():
		if img.decompress() != OK:
			return -1
	if img.get_width() > ALPHA_PROBE_SIZE or img.get_height() > ALPHA_PROBE_SIZE:
		img.resize(ALPHA_PROBE_SIZE, ALPHA_PROBE_SIZE, Image.INTERPOLATE_NEAREST)
	img.convert(Image.FORMAT_RGBA8)

	var has_zero := false
	for y in img.get_height():
		for x in img.get_width():
			var px := img.get_pixel(x, y)
			var v: float = px.a if use_alpha else px.r
			if v < 0.01:
				has_zero = true
			elif v < 0.99:
				# Полупрозрачный пиксель: нужен именно Blend (стекло, дым, листва).
				return 2
	return 1 if has_zero else 0


func _tile_ids(slot: String) -> Array:
	var set_res: UDIMTextureSet = _tiles_of(slot)
	if set_res == null or not set_res.has_tiles():
		return []
	return set_res.get_tile_ids()


## Компонент vec4 для канала упакованной карты; пустая строка — канал выключен.
static func _channel_component(channel: int) -> String:
	match channel:
		Channel.R:
			return "r"
		Channel.G:
			return "g"
		Channel.B:
			return "b"
		Channel.A:
			return "a"
	return ""


func _build_code() -> String:
	_used_params.clear()
	var resolved_alpha := _resolved_alpha_mode()
	# Упакованная карта (ORM): какие компоненты брать для AO / Roughness / Metallic.
	var has_packed := not _tile_ids("packed").is_empty()
	var packed_ao := _channel_component(packed_ao_channel) if has_packed else ""
	var packed_roughness := _channel_component(packed_roughness_channel) if has_packed else ""
	var packed_metallic := _channel_component(packed_metallic_channel) if has_packed else ""

	var code := "// Сгенерировано UDIMMaterial (аддон UDIM Textures). Правки затрутся.\n"
	code += "shader_type spatial;\n"
	var cull := "cull_back"
	if cull_mode == CullMode.CULL_FRONT:
		cull = "cull_front"
	elif cull_mode == CullMode.CULL_DISABLED:
		cull = "cull_disabled"
	var modes: Array[String] = ["blend_mix"]
	if resolved_alpha == AlphaMode.BLEND:
		# Непрозрачные части (alpha >= 0.99) пишут глубину в prepass, поэтому
		# ручка/рама не просвечивают сквозь стекло того же материала. Полупрозрачные
		# пиксели (стекло alpha 0.18) в prepass отбрасываются и остаются в Blend.
		modes.append("depth_prepass_alpha")
	modes.append_array(["depth_draw_opaque", cull, "diffuse_burley", "specular_schlick_ggx"])
	code += "render_mode " + ", ".join(modes) + ";\n\n"

	# Сэмплеры тайлов: по одному на тайл каждой карты.
	# В UDIM-режиме тайл выбирается по UV, в обычном — один тайл на карту с повтором.
	var wrap := "repeat_disable" if udim_mode else "repeat_enable"
	for slot in SLOTS:
		var ids := _tile_ids(slot)
		if not udim_mode and ids.size() > 1:
			push_warning("UDIMMaterial: режим UV выключен — в слое '%s' используется только тайл %d." % [slot, int(ids[0])])
			ids = [ids[0]]
		if ids.size() > WARN_TILES_PER_SET:
			push_warning("UDIMMaterial: в слое '%s' %d тайлов — шейдер получится тяжёлым." % [slot, ids.size()])
		for id in ids:
			var hints := "filter_linear_mipmap_anisotropic, " + wrap
			if slot in SRGB_SLOTS:
				hints = "source_color, " + hints
			code += "uniform sampler2D %s_%d : %s;\n" % [slot, int(id), hints]
			_used_params.append("%s_%d" % [slot, int(id)])
	code += "\n"

	# Скалярные параметры.
	code += "uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);\n"
	code += "uniform float specular = 0.5;\n"
	code += "uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);\n"
	code += "uniform float emission_energy = 1.0;\n"
	code += "uniform bool use_vertex_color = false;\n"
	_used_params.append_array(["albedo_color", "specular", "emission_color", "emission_energy", "use_vertex_color"])
	if resolved_alpha == AlphaMode.SCISSOR:
		code += "uniform float alpha_scissor = 0.5;\n"
		_used_params.append("alpha_scissor")
	if _tile_ids("metallic").is_empty() and packed_metallic.is_empty():
		code += "uniform float metallic = 1.0;\n"
		_used_params.append("metallic")
	if _tile_ids("roughness").is_empty() and packed_roughness.is_empty():
		code += "uniform float roughness = 1.0;\n"
		_used_params.append("roughness")
	if not _tile_ids("normal").is_empty():
		code += "uniform float normal_strength = 1.0;\n"
		code += "uniform bool normal_flip_y = false;\n"
		_used_params.append_array(["normal_strength", "normal_flip_y"])
	if not _tile_ids("ao").is_empty() or not packed_ao.is_empty():
		code += "uniform float ao_strength = 1.0;\n"
		_used_params.append("ao_strength")
	if not _tile_ids("height").is_empty():
		code += "uniform float height_scale = 0.03;\n"
		code += "uniform int height_steps = 8;\n"
		code += "uniform float height_base = 0.5;\n"
		code += "uniform bool height_flip = false;\n"
		_used_params.append_array(["height_scale", "height_steps", "height_base", "height_flip"])
	code += "\n"

	# Функции выборки карт по UV (одно имя на слот: map_<слот>).
	for slot in SLOTS:
		if slot == "height":
			continue
		var ids := _tile_ids(slot)
		if ids.is_empty():
			continue
		if not udim_mode:
			ids = [ids[0]]
		code += "vec4 map_%s(vec2 uv) {\n" % slot
		if udim_mode:
			code += "\tvec2 cell = floor(uv);\n"
			code += "\tvec2 local = uv - cell;\n"
			for id in ids:
				var cell := UDIMTextureSet.udim_to_cell(int(id))
				code += "\tif (cell == vec2(%d.0, %d.0)) { return texture(%s_%d, local); }\n" % [cell.x, cell.y, slot, int(id)]
			code += "\treturn vec4(0.0);\n"
		else:
			code += "\treturn texture(%s_%d, uv);\n" % [slot, int(ids[0])]
		code += "}\n\n"

	if not _tile_ids("height").is_empty():
		# Высота относительно плоскости меша: >0 — выше неё, <0 — ниже.
		if udim_mode:
			code += "float height_dh(vec2 cell, vec2 local) {\n"
			code += "\tfloat h = -1.0;\n"
			for id in _tile_ids("height"):
				var hcell := UDIMTextureSet.udim_to_cell(int(id))
				code += "\tif (cell == vec2(%d.0, %d.0)) { h = texture(height_%d, local).r; }\n" % [hcell.x, hcell.y, int(id)]
			code += "\tif (h < 0.0) { return 0.0; }\n"
		else:
			code += "float height_dh(vec2 uv) {\n"
			code += "\tfloat h = texture(height_%d, uv).r;\n" % int(_tile_ids("height")[0])
		code += "\tif (height_flip) { h = 1.0 - h; }\n"
		code += "\treturn h - height_base;\n"
		code += "}\n\n"

		# Смещение UV по параллаксу: луч из камеры идёт от верха рельефа вниз и ищет
		# пересечение с картой высот (parallax occlusion). Метод неподвижной точки
		# расходится на резких перепадах высот, а смещение / view_ts.z раздувается
		# у скользящих углов — поэтому шаги линейные, а у скользящих углов эффект
		# плавно затухает.
		code += "vec2 parallax_uv(vec2 uv, vec3 t, vec3 b, vec3 n, vec3 view_dir) {\n"
		if udim_mode:
			code += "\tvec2 cell = floor(uv);\n"
			code += "\tvec2 base_uv = uv - cell;\n"
		else:
			code += "\tvec2 base_uv = uv;\n"
		code += "\tfloat lt = dot(t, t);\n"
		code += "\tfloat lb = dot(b, b);\n"
		code += "\tfloat ln = dot(n, n);\n"
		code += "\tif (lt < 1e-8 || lb < 1e-8 || ln < 1e-8) { return uv; }\n"
		code += "\tvec3 view_ts = normalize(vec3(dot(view_dir, t / sqrt(lt)), dot(view_dir, b / sqrt(lb)), dot(view_dir, n / sqrt(ln))));\n"
		# TANGENT смотрит вдоль +U, BINORMAL — вверх экрана, т.е. вдоль -V,
		# поэтому вертикальная составляющая смещения берётся со знаком минус.
		code += "\tfloat facing = clamp(view_ts.z, 0.0, 1.0);\n"
		code += "\tfloat fade = smoothstep(0.1, 0.6, facing);\n"
		code += "\tvec2 dir = vec2(view_ts.x, -view_ts.y) / max(facing, 0.25) * height_scale * fade;\n"
		code += "\tif (dot(dir, dir) < 1e-12) { return uv; }\n"
		code += "\tint steps = clamp(height_steps, 1, 32);\n"
		code += "\tfloat dz = 1.0 / float(steps);\n"
		code += "\tfloat z = 1.0 - height_base;\n"
		if udim_mode:
			code += "\tvec2 p = clamp(base_uv + dir * z, vec2(0.0005), vec2(0.9995));\n"
		else:
			code += "\tvec2 p = base_uv + dir * z;\n"
		code += "\tfloat g_prev = z - height_dh(%s);\n" % ("cell, p" if udim_mode else "p")
		code += "\tif (g_prev <= 0.0) { return %s; }\n" % ("cell + p" if udim_mode else "p")
		code += "\tfor (int i = 1; i <= 32; i++) {\n"
		code += "\t\tif (i > steps) { break; }\n"
		code += "\t\tfloat z_cur = z - dz;\n"
		if udim_mode:
			code += "\t\tvec2 p_cur = clamp(base_uv + dir * z_cur, vec2(0.0005), vec2(0.9995));\n"
			code += "\t\tfloat g_cur = z_cur - height_dh(cell, p_cur);\n"
		else:
			code += "\t\tvec2 p_cur = base_uv + dir * z_cur;\n"
			code += "\t\tfloat g_cur = z_cur - height_dh(p_cur);\n"
		code += "\t\tif (g_cur <= 0.0) {\n"
		code += "\t\t\tfloat w = g_prev / (g_prev - g_cur);\n"
		if udim_mode:
			code += "\t\t\treturn cell + clamp(mix(p, p_cur, w), vec2(0.0005), vec2(0.9995));\n"
		else:
			code += "\t\t\treturn mix(p, p_cur, w);\n"
		code += "\t\t}\n"
		code += "\t\tz = z_cur;\n"
		code += "\t\tp = p_cur;\n"
		code += "\t\tg_prev = g_cur;\n"
		code += "\t}\n"
		code += "\treturn %s;\n" % ("cell + p" if udim_mode else "p")
		code += "}\n\n"

	# Фрагментный шейдер.
	code += "void fragment() {\n"
	code += "\tvec2 uv = UV;\n"
	if not _tile_ids("height").is_empty():
		code += "\tif (height_scale > 0.0) { uv = parallax_uv(UV, TANGENT, BINORMAL, NORMAL, VIEW); }\n"
	code += "\tvec4 albedo_tex = vec4(1.0);\n"
	if not _tile_ids("albedo").is_empty():
		code += "\talbedo_tex = map_albedo(uv);\n"
	code += "\tALBEDO = albedo_color.rgb * albedo_tex.rgb;\n"
	code += "\tif (use_vertex_color) { ALBEDO *= COLOR.rgb; }\n"

	if not _tile_ids("metallic").is_empty():
		code += "\tMETALLIC = map_metallic(uv).r;\n"
	elif not packed_metallic.is_empty():
		code += "\tMETALLIC = map_packed(uv).%s;\n" % packed_metallic
	else:
		code += "\tMETALLIC = metallic;\n"
	if not _tile_ids("roughness").is_empty():
		code += "\tROUGHNESS = map_roughness(uv).r;\n"
	elif not packed_roughness.is_empty():
		code += "\tROUGHNESS = map_packed(uv).%s;\n" % packed_roughness
	else:
		code += "\tROUGHNESS = roughness;\n"
	code += "\tSPECULAR = specular;\n"

	if not _tile_ids("normal").is_empty():
		code += "\tvec3 normal_tex = map_normal(uv).rgb;\n"
		code += "\tif (normal_flip_y) { normal_tex.g = 1.0 - normal_tex.g; }\n"
		code += "\tNORMAL_MAP = normal_tex;\n"
		code += "\tNORMAL_MAP_DEPTH = normal_strength;\n"

	code += "\tEMISSION = emission_color.rgb * emission_energy;\n"
	if not _tile_ids("emission").is_empty():
		code += "\tEMISSION *= map_emission(uv).rgb;\n"

	if not _tile_ids("ao").is_empty():
		code += "\tAO = mix(1.0, map_ao(uv).r, ao_strength);\n"
	elif not packed_ao.is_empty():
		code += "\tAO = mix(1.0, map_packed(uv).%s, ao_strength);\n" % packed_ao

	# Прозрачность: Opacity-карта (если есть) умножается на альфу BaseColor.
	if resolved_alpha != AlphaMode.OPAQUE:
		code += "\tfloat alpha = albedo_color.a * albedo_tex.a;\n"
		if not _tile_ids("opacity").is_empty():
			code += "\talpha *= map_opacity(uv).r;\n"
		if resolved_alpha == AlphaMode.SCISSOR:
			code += "\tif (alpha < alpha_scissor) { discard; }\n"
		else:
			code += "\tALPHA = alpha;\n"

	# Двусторонний режим: Godot не переворачивает нормали задних граней сам,
	# без этого внутренняя сторона меша-«скорлупки» была бы чёрной.
	if cull_mode == CullMode.CULL_DISABLED:
		code += "\tif (!FRONT_FACING) { NORMAL = -NORMAL; }\n"
	code += "}\n"

	return code


func _apply_params() -> void:
	var values := {
		"albedo_color": albedo_color,
		"specular": specular,
		"emission_color": emission_color,
		"emission_energy": emission_energy,
		"alpha_scissor": alpha_scissor,
		"use_vertex_color": use_vertex_color,
		"metallic": metallic,
		"roughness": roughness,
		"normal_strength": normal_strength,
		"normal_flip_y": normal_flip_y,
		"ao_strength": ao_strength,
		"height_scale": height_scale,
		"height_steps": height_steps,
		"height_base": height_base,
		"height_flip": height_flip,
	}
	for param in _used_params:
		if values.has(param):
			set_shader_parameter(param, values[param])

	for slot in SLOTS:
		var set_res: UDIMTextureSet = _tiles_of(slot)
		if set_res == null:
			continue
		var found := set_res.get_tiles()
		for id in found.keys():
			var param := "%s_%d" % [slot, int(id)]
			if param in _used_params:
				set_shader_parameter(param, found[id])


## Раскладывает PNG из [member png_textures] по слотам: слово в имени -> карта,
## четырёхзначный номер -> тайл UDIM.
func sort_textures() -> void:
	_sort_queued = false
	if _sorting:
		return
	if png_textures.is_empty():
		push_warning("UDIMMaterial: поле PNG пустое — перетащи в него файлы текстур.")
		return

	var groups := {}
	var skipped: Array[String] = []
	for tex in png_textures:
		if tex == null:
			continue
		var file := tex.resource_path.get_file()
		if file.is_empty():
			file = tex.resource_name
		var slot := _slot_for_name(file.get_basename())
		if slot.is_empty():
			skipped.append(file)
			continue
		var udim := _udim_of_file(file)
		if not groups.has(slot):
			groups[slot] = {}
		var slot_tiles: Dictionary = groups[slot]
		slot_tiles[udim] = tex

	if groups.is_empty():
		push_warning("UDIMMaterial: в именах файлов нет ключевых слов карты (BaseColor, Roughness, Normal, Height, AO, Emission).")
		return

	# Пакетная раскладка: слоты назначаются без пересборки шейдера на каждом шаге,
	# один _refresh() в конце (иначе редактор делает несколько компиляций подряд).
	_sorting = true
	_suspend_refresh = true

	# UDIM определяется по номерам в именах: есть 1002 и выше -> UDIM-режим,
	# все файлы без номеров -> обычные текстуры с повтором.
	var detected_udim := false
	for slot in groups.keys():
		if UDIMTextureSet.is_udim_tiles(groups[slot]):
			detected_udim = true
			break
	if detected_udim != udim_mode:
		udim_mode = detected_udim
		print("UDIMMaterial: режим UV определён автоматически: ",
			"UDIM (тайлы по UV)" if detected_udim else "обычные текстуры (повтор UV)")

	var bound: Array[String] = []
	var cleared: Array[String] = []
	for slot in SLOTS:
		if not groups.has(slot):
			if _tiles_of(slot) != null:
				set(slot + "_tiles", null)
				cleared.append(slot)
			continue
		var slot_tiles: Dictionary = groups[slot]
		var ids := slot_tiles.keys()
		ids.sort()
		var set_res := UDIMTextureSet.new()
		set_res.auto_scan = false
		set_res.tiles = slot_tiles
		set(slot + "_tiles", set_res)
		var id_text: Array[String] = []
		for id in ids:
			id_text.append(str(int(id)))
		bound.append("%s: тайлы %s" % [slot, ", ".join(id_text)])

	print("UDIMMaterial: разложено PNG по слотам: %d" % bound.size())
	for line in bound:
		print("  ", line)
	if not skipped.is_empty():
		print("UDIMMaterial: пропущены (нет слова карты в имени): ", ", ".join(skipped))
	if not cleared.is_empty():
		print("UDIMMaterial: очищены слоты без PNG: ", ", ".join(cleared))
	_suspend_refresh = false
	_sorting = false
	emit_changed()
	_refresh()


## Номер тайла из имени файла: "Skin_BaseColor.1002.png" -> 1002.
## Если четырёхзначного номера нет, файл считается тайлом 1001.
static func _udim_of_file(file_name: String) -> int:
	var base := file_name.get_basename()
	var regex := RegEx.create_from_string("(?:^|[._\\- ])(\\d{4})(?:$|[._\\- ])")
	var m := regex.search(base)
	if m != null:
		var udim := int(m.get_string(1))
		if UDIMTextureSet.is_valid_udim(udim):
			return udim
	return 1001


## Открывает диалог выбора папки с тайлами (только в редакторе).
func pick_folder() -> void:
	if not Engine.is_editor_hint():
		return
	var base := EditorInterface.get_base_control()
	if base == null:
		return
	var dialog := FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_RESOURCES
	dialog.title = "Папка с UDIM-тайлами"
	dialog.dir_selected.connect(_on_folder_selected.bind(dialog))
	dialog.canceled.connect(dialog.queue_free)
	if not import_folder.is_empty():
		dialog.current_dir = import_folder
	base.add_child(dialog)
	dialog.popup_centered_ratio(0.35)


func _on_folder_selected(dir: String, dialog: FileDialog) -> void:
	dialog.queue_free()
	import_folder = dir if dir.begins_with("res://") else ProjectSettings.localize_path(dir)
	scan_folder()


## Раскладывает тайлы из [member import_folder] по слотам по именам файлов.
func scan_folder() -> void:
	if import_folder.is_empty():
		push_warning("UDIMMaterial: не задана папка импорта (или перетащи PNG в поле Png Textures).")
		return

	var groups := UDIMTextureSet.group_folder(import_folder)
	if groups.is_empty():
		push_warning("UDIMMaterial: в '%s' нет текстур (name.1001.png или Wood_BaseColor.png)" % import_folder)
		return

	# UDIM или обычная текстура — по номерам тайлов в именах файлов.
	var detected_udim := false
	for base_name in groups.keys():
		if UDIMTextureSet.is_udim_tiles(groups[base_name]):
			detected_udim = true
			break
	if detected_udim != udim_mode:
		udim_mode = detected_udim
		print("UDIMMaterial: режим UV определён автоматически: ",
			"UDIM (тайлы по UV)" if detected_udim else "обычные текстуры (повтор UV)")

	var bound: Array[String] = []
	var skipped: Array[String] = []
	# Пакетно: один _refresh() после раскладки всех слотов, а не на каждый слот.
	_suspend_refresh = true
	for base_name in groups.keys():
		var map_name: String = base_name
		if not import_prefix.is_empty():
			if not map_name.begins_with(import_prefix):
				continue
			map_name = map_name.substr(import_prefix.length())

		var slot := _slot_for_name(map_name)
		if slot.is_empty():
			skipped.append(map_name)
			continue

		var set_res := UDIMTextureSet.new()
		set_res.auto_scan = false
		set_res.folder = import_folder
		set_res.base_name = base_name
		set_res.tiles = groups[base_name]
		set(slot + "_tiles", set_res)
		bound.append("%s -> %s" % [map_name, slot])

	print("UDIMMaterial: привязано карт: %d" % bound.size())
	for line in bound:
		print("  ", line)
	if not skipped.is_empty():
		print("UDIMMaterial: пропущены (нет подходящего слота): ", ", ".join(skipped))
	_suspend_refresh = false
	emit_changed()
	_refresh()


static func _slot_for_name(map_name: String) -> String:
	var lower := map_name.to_lower()
	var best_slot := ""
	var best_len := 0
	for slot in MAP_KEYWORDS.keys():
		for keyword in MAP_KEYWORDS[slot]:
			if lower.contains(keyword) and keyword.length() > best_len:
				best_slot = slot
				best_len = keyword.length()
	return best_slot
