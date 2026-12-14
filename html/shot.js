(() => {
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'origin_phone';
const canvas = document.createElement('canvas');
const gl = canvas.getContext('webgl', { preserveDrawingBuffer: true, antialias: false, alpha: false, depth: false, stencil: false });
let prog, tex, flipLoc, queue = [], busy = false;

function shader(type, src) {
  const s = gl.createShader(type);
  gl.shaderSource(s, src);
  gl.compileShader(s);
  return s;
}

function gameTexture() {
  const t = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, t);
  gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 255, 255]));
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT);
  gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  return t;
}

function init() {
  if (!gl) return false;
  if (prog) return true;
  prog = gl.createProgram();
  gl.attachShader(prog, shader(gl.VERTEX_SHADER, 'attribute vec2 p;uniform float f;varying vec2 uv;void main(){uv=vec2((p.x+1.0)*0.5,f>0.5?1.0-(p.y+1.0)*0.5:(p.y+1.0)*0.5);gl_Position=vec4(p,0.0,1.0);}'));
  gl.attachShader(prog, shader(gl.FRAGMENT_SHADER, 'precision mediump float;varying vec2 uv;uniform sampler2D t;void main(){gl_FragColor=vec4(texture2D(t,uv).rgb,1.0);}'));
  gl.linkProgram(prog);
  gl.useProgram(prog);
  const buf = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buf);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const loc = gl.getAttribLocation(prog, 'p');
  gl.enableVertexAttribArray(loc);
  gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
  gl.uniform1i(gl.getUniformLocation(prog, 't'), 0);
  flipLoc = gl.getUniformLocation(prog, 'f');
  tex = gameTexture();
  return true;
}

function send(id, data) {
  fetch(`https://${RES}/shot`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id, data }) }).catch(() => {});
}

function next() {
  if (busy || !queue.length) return;
  busy = true;
  const job = queue.shift();
  if (!init()) { send(job.id, null); busy = false; return next(); }
  const W = window.innerWidth || screen.width || 1920, H = window.innerHeight || screen.height || 1080;
  const s = Math.min(1, (job.width || 1600) / W);
  canvas.width = Math.round(W * s);
  canvas.height = Math.round(H * s);
  gl.viewport(0, 0, canvas.width, canvas.height);
  gl.uniform1f(flipLoc, job.flip ? 1 : 0);
  let frames = 0;
  const draw = () => {
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, tex);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    if (++frames < 3) return requestAnimationFrame(draw);
    let data = null;
    try { data = canvas.toDataURL('image/jpeg', job.quality || 0.85); } catch (e) {}
    send(job.id, data);
    busy = false;
    next();
  };
  requestAnimationFrame(draw);
}

window.addEventListener('message', e => {
  const d = e.data || {};
  if (d.type === 'shot') { queue.push(d); next(); }
});

})();
