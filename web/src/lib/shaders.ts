/** Prepares the two halves of a drawing beside the page, where the browser can, instead of making the page wait for them. */
export async function prepare(gl: WebGL2RenderingContext, vertex: string, fragment: string) {
  const beside = gl.getExtension("KHR_parallel_shader_compile");
  const made = gl.createProgram();
  for (const [kind, source] of [
    [gl.VERTEX_SHADER, vertex],
    [gl.FRAGMENT_SHADER, fragment],
  ] as const) {
    const shader = gl.createShader(kind);
    if (!shader) return null;
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(made, shader);
  }
  gl.linkProgram(made);
  while (beside && !gl.isContextLost() && !gl.getProgramParameter(made, beside.COMPLETION_STATUS_KHR))
    await new Promise((done) => setTimeout(done, 12));
  return gl.getProgramParameter(made, gl.LINK_STATUS) ? made : null;
}
