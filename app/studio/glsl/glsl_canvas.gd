# SPDX-License-Identifier: GPL-3.0-or-later
class_name GlslCanvas
extends RefCounted
## Draws a [GlslSource] on the graphics chip into a texture of its own, small: a web page's shader is written for a
## desktop's, and what stands behind the screens is soft. It compiles the shader itself, without Godot's shader
## language, so what the web takes, it takes. Its work is done on the thread that draws.

## The texture's short side, in pixels.
const SHORT_SIDE := 480
const _VERTEX := "#version 450
void main() {
	vec2 at = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
	gl_Position = vec4(at * 2.0 - 1.0, 0.0, 1.0);
}"

## The picture, once [method compile] took a shader.
var texture := Texture2DRD.new()
## What the compiler said against the shader compiled last.
var said := ""
var size := Vector2i.ZERO

var _shader := RID()
var _pipeline := RID()
var _target := RID()
var _framebuffer := RID()
var _block := RID()
var _uniforms := RID()


## Gives the chip's memory back: to call once nothing shows [member texture] any more.
func release() -> void:
	if size != Vector2i.ZERO:
		RenderingServer.call_on_render_thread(_free_all)


## Compiles [param source] for a screen of the shape [param screen]; false when the chip's compiler refuses it. Without
## a graphics chip (the tests), it takes any shader and draws nothing.
func compile(source: GlslSource, screen: Vector2) -> bool:
	var device := RenderingServer.get_rendering_device()
	if device == null:
		return true
	var stages := RDShaderSource.new()
	stages.source_vertex = _VERTEX
	stages.source_fragment = source.code
	var compiled := device.shader_compile_spirv_from_source(stages)
	said = compiled.compile_error_fragment
	if said:
		return false
	var share := SHORT_SIDE / maxf(minf(screen.x, screen.y), 1.0)
	size = Vector2i((screen * minf(share, 1.0)).round()).max(Vector2i.ONE)
	var bytes := source.block({}, size, 0.0, [])
	RenderingServer.call_on_render_thread(_make.bind(compiled, bytes))
	return true


## Draws the shader with the block [param bytes] ([method GlslSource.block]), before the frame that shows it.
func draw(bytes: PackedByteArray) -> void:
	if size != Vector2i.ZERO:
		RenderingServer.call_on_render_thread(_draw.bind(bytes))


func _make(compiled: RDShaderSPIRV, bytes: PackedByteArray) -> void:
	var device := RenderingServer.get_rendering_device()
	_shader = device.shader_create_from_spirv(compiled)
	if not _shader.is_valid():
		return
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	format.width = size.x
	format.height = size.y
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	_target = device.texture_create(format, RDTextureView.new())
	_framebuffer = device.framebuffer_create([_target])
	var blend := RDPipelineColorBlendState.new()
	blend.attachments = [RDPipelineColorBlendStateAttachment.new()]
	_pipeline = device.render_pipeline_create(_shader, device.framebuffer_get_format(_framebuffer), -1,
		RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(),
		RDPipelineDepthStencilState.new(), blend)
	_block = device.uniform_buffer_create(bytes.size(), bytes)
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
	uniform.binding = 0
	uniform.add_id(_block)
	_uniforms = device.uniform_set_create([uniform], _shader, 0)
	texture.texture_rd_rid = _target


func _draw(bytes: PackedByteArray) -> void:
	var device := RenderingServer.get_rendering_device()
	if not _pipeline.is_valid():
		return
	device.buffer_update(_block, 0, bytes.size(), bytes)
	var list := device.draw_list_begin(_framebuffer, RenderingDevice.DRAW_CLEAR_COLOR_0, PackedColorArray([Color.BLACK]))
	device.draw_list_bind_render_pipeline(list, _pipeline)
	device.draw_list_bind_uniform_set(list, _uniforms, 0)
	device.draw_list_draw(list, false, 1, 3)
	device.draw_list_end()


func _free_all() -> void:
	texture.texture_rd_rid = RID()
	var device := RenderingServer.get_rendering_device()
	for each: RID in [_uniforms, _block, _pipeline, _framebuffer, _target, _shader]:
		if each.is_valid():
			device.free_rid(each)
	_pipeline = RID()
