<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import QRCode from 'qrcode'
import { Document, Packer, Paragraph, TextRun, ImageRun, HeadingLevel, PageBreak } from 'docx'
import { listQuestions, saveQuestion, deleteQuestion, exportBackup, importBackup } from './db'
import ParentView from './components/ParentView.vue'

const SUBJECTS = ['语文', '数学', '英语', '物理', '化学', '道法', '历史']

const view = ref('list')
const loading = ref(false)
const questions = ref([])
const activeId = ref(null)
const selectedIds = ref(new Set())
const filterSubject = ref('全部')
const filterStatus = ref('全部')
const sortBy = ref('updatedDesc')
const exportIncludeContent = ref(true)
const exportIncludeMistake = ref(true)
const exportIncludeAi = ref(true)
const exportIncludeImages = ref(true)
const exportLayout = ref('small') // small: 2-3 per page with space; large: one per page
const qrDataUrl = ref('')
const currentUrl = ref('')
const apiKey = ref(localStorage.getItem('ds_api_key') || '')
const aiLoading = ref(false)
const aiResult = ref('')

function saveApiKey() {
  localStorage.setItem('ds_api_key', apiKey.value.trim())
  alert('API Key 已保存到本机浏览器（localStorage）')
}

const networkHint = computed(() => {
  const host = window.location.hostname
  if (host === 'localhost' || host === '127.0.0.1') {
    return '你当前用 localhost 打开，手机/iPad 无法直接访问。请在同一 Wi‑Fi 下，用电脑的局域网 IP 打开本页面（Vite 启动后会显示 Network 地址），再生成二维码。'
  }
  return `你当前以局域网地址 ${host} 访问，手机扫码生成的二维码可用于同一 Wi‑Fi 下的设备。`
})

async function makeQr() {
  currentUrl.value = window.location.href
  try {
    qrDataUrl.value = await QRCode.toDataURL(currentUrl.value, { width: 220, margin: 1 })
  } catch (e) {
    alert('生成二维码失败：' + (e?.message || e))
  }
}

function buildAiPrompt(mode) {
  const subj = form.subject || '未知学科'
  const allowBeyondGrade1 = ['语文', '数学', '英语', '物理'].includes(subj)
  const scopeText = allowBeyondGrade1
    ? '允许知识范围扩展到初中阶段（不限制在初一），但仍应以学科常识为准。'
    : '默认仅限上海初一（七年级）常见范围，不要超出初一范围。'
  const base = `你是初一学生（上海）的学习辅导助手。当前学科：${subj}。题目标题：${form.title || '（无）'}。题目内容/备注：${form.content || '（无）'}。学生自述错因：${form.mistakeReason || '（无）'}。`
  const rules = `规则：${scopeText} 若你认为需要讲解超出上述允许范围的内容，必须先明确警告“这部分内容超出允许范围”，说明超出点，并询问“你是否希望继续了解超出范围的内容？”。在用户未明确同意前，不要输出超出范围的详细讲解。回答使用中文，适合初一学生理解。`
  let task = ''
  if (mode === 'guide') task = '请先只做引导：用2-3个问题引导学生自己思考这道题的考点和解题第一步，不要直接给完整答案。'
  if (mode === 'hint') task = '请给1-2条小提示（指出知识点方向或关键步骤），不要一次给出完整解法。'
  if (mode === 'solve') task = '请给出分步讲解。若涉及允许范围内内容正常讲解；若必须涉及超出允许范围内容，先警告并征求同意（若你在本次回答中判断需要超出，请按规则先警告并询问）。'
  return `${base}\n\n${rules}\n\n任务：${task}`
}

async function extractTextFromImages() {
  const key = apiKey.value.trim()
  if (!key) {
    alert('请先填写并保存 Deepseek API Key')
    return
  }
  if (!form.images || form.images.length === 0) {
    alert('请先上传至少一张试卷照片')
    return
  }
  aiLoading.value = true
  aiResult.value = ''
  try {
    const imgDataUrl = form.images[0]
    const prompt = '请识别这张图片中的试题内容，尽量完整、准确地提取文字（包括题号、题干、选项等）。只输出提取的题目文字，不要额外解释。'
    const resp = await fetch('https://api.deepseek.com/chat/completions', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${key}`
      },
      body: JSON.stringify({
        model: 'deepseek-chat',
        messages: [
          {
            role: 'user',
            content: [
              { type: 'text', text: prompt },
              { type: 'image_url', image_url: { url: imgDataUrl } }
            ]
          }
        ],
        temperature: 0.2
      })
    })
    if (!resp.ok) {
      const t = await resp.text()
      throw new Error(`API错误 ${resp.status}: ${t.slice(0, 200)}`)
    }
    const data = await resp.json()
    const content = data?.choices?.[0]?.message?.content || ''
    if (!content.trim()) {
      alert('未识别到文字内容')
      return
    }
    form.content = content.trim()
    alert('已将识别结果填入“题目内容/备注”，请检查并修改。')
  } catch (e) {
    alert('识别失败：' + (e?.message || String(e)) + '\n提示：若模型不支持图片，请改用文字输入或更换支持视觉的模型。')
  } finally {
    aiLoading.value = false
  }
}

async function askAi(mode) {
  const key = apiKey.value.trim()
  if (!key) {
    alert('请先填写 Deepseek API Key，并点击“保存Key”')
    return
  }
  if (!form.title.trim()) {
    alert('请先填写题目标题，再使用 AI 辅导')
    return
  }
  aiLoading.value = true
  aiResult.value = ''
  try {
    const prompt = buildAiPrompt(mode)
    const resp = await fetch('https://api.deepseek.com/chat/completions', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${key}`
      },
      body: JSON.stringify({
        model: 'deepseek-chat',
        messages: [
          { role: 'user', content: prompt }
        ],
        temperature: 0.4
      })
    })
    if (!resp.ok) {
      const t = await resp.text()
      throw new Error(`API错误 ${resp.status}: ${t.slice(0, 200)}`)
    }
    const data = await resp.json()
    const content = data?.choices?.[0]?.message?.content || '（无返回内容）'
    aiResult.value = content
  } catch (e) {
    aiResult.value = '调用失败：' + (e?.message || String(e))
  } finally {
    aiLoading.value = false
  }
}

function appendAiToNote() {
  if (!aiResult.value) return
  const prefix = form.aiGuideNote ? '\n\n---\n\n' : ''
  form.aiGuideNote = (form.aiGuideNote || '') + prefix + `[AI辅导 ${new Date().toLocaleString('zh-CN')}]\n${aiResult.value}`
  aiResult.value = ''
  alert('已追加到“AI 辅导记录”字段，记得点击“保存”')
}

const form = reactive({
  id: '',
  subject: '数学',
  title: '',
  content: '',
  mistakeReason: '',
  status: '待巩固',
  questionType: '小题',
  aiGuideNote: '',
  images: [],
  createdAt: 0,
  updatedAt: 0
})

const current = computed(() => questions.value.find(q => q.id === activeId.value) || null)
const filteredQuestions = computed(() => {
  let list = questions.value
  if (filterSubject.value !== '全部') {
    list = list.filter(q => q.subject === filterSubject.value)
  }
  if (filterStatus.value !== '全部') {
    list = list.filter(q => (q.status || '待巩固') === filterStatus.value)
  }
  const arr = [...list]
  if (sortBy.value === 'updatedDesc') {
    arr.sort((a, b) => (b.updatedAt || 0) - (a.updatedAt || 0))
  } else if (sortBy.value === 'updatedAsc') {
    arr.sort((a, b) => (a.updatedAt || 0) - (b.updatedAt || 0))
  } else if (sortBy.value === 'exportDesc') {
    arr.sort((a, b) => (b.exportCount || 0) - (a.exportCount || 0))
  } else if (sortBy.value === 'exportAsc') {
    arr.sort((a, b) => (a.exportCount || 0) - (b.exportCount || 0))
  }
  return arr
})

function resetForm() {
  form.id = ''
  form.subject = '数学'
  form.title = ''
  form.content = ''
  form.mistakeReason = ''
  form.status = '待巩固'
  form.questionType = '小题'
  form.aiGuideNote = ''
  form.images = []
  form.createdAt = 0
  form.updatedAt = 0
}

async function refresh() {
  loading.value = true
  try {
    questions.value = await listQuestions()
    selectedIds.value = new Set()
  } finally {
    loading.value = false
  }
}

function toggleSelect(id) {
  const next = new Set(selectedIds.value)
  if (next.has(id)) next.delete(id)
  else next.add(id)
  selectedIds.value = next
}

function selectAll() {
  selectedIds.value = new Set(filteredQuestions.value.map(q => q.id))
}

function clearSelection() {
  selectedIds.value = new Set()
}

function openNew() {
  resetForm()
  view.value = 'edit'
}

function openEdit(item) {
  form.id = item.id
  form.subject = item.subject || '数学'
  form.title = item.title || ''
  form.content = item.content || ''
  form.mistakeReason = item.mistakeReason || ''
  form.status = item.status || '待巩固'
  form.questionType = item.questionType || '小题'
  form.aiGuideNote = item.aiGuideNote || ''
  form.images = Array.isArray(item.images) ? [...item.images] : []
  form.createdAt = item.createdAt || Date.now()
  form.updatedAt = item.updatedAt || Date.now()
  view.value = 'edit'
}

function openDetail(item) {
  activeId.value = item.id
  view.value = 'detail'
}

const editingImage = ref('')
const editingRotation = ref(0)
const pendingFileInput = ref(null)
const previewImage = ref('')

function openEditorFromDataUrl(dataUrl) {
  editingImage.value = dataUrl
  editingRotation.value = 0
}

function onPickImages(event, fromCamera = false) {
  const files = Array.from(event.target.files || [])
  if (files.length === 0) return
  pendingFileInput.value = event.target
  const file = files[0]
  const reader = new FileReader()
  reader.onload = () => {
    const dataUrl = reader.result
    if (typeof dataUrl === 'string') {
      openEditorFromDataUrl(dataUrl)
    }
    event.target.value = ''
  }
  reader.onerror = () => {
    alert('读取图片失败：' + file.name)
    event.target.value = ''
  }
  reader.readAsDataURL(file)
}

function rotateEditing(deg) {
  editingRotation.value = (editingRotation.value + deg + 360) % 360
}

function cancelEditing() {
  editingImage.value = ''
  editingRotation.value = 0
}

function confirmEditing() {
  if (!editingImage.value) return
  const img = new Image()
  img.onload = () => {
    try {
      const rot = editingRotation.value
      const swap = rot === 90 || rot === 270
      const srcW = img.width
      const srcH = img.height
      const outW0 = swap ? srcH : srcW
      const outH0 = swap ? srcW : srcH
      const maxW = 1280
      const scale = outW0 > maxW ? maxW / outW0 : 1
      const canvas = document.createElement('canvas')
      canvas.width = Math.round(outW0 * scale)
      canvas.height = Math.round(outH0 * scale)
      const ctx = canvas.getContext('2d')
      ctx.translate(canvas.width / 2, canvas.height / 2)
      ctx.rotate((rot * Math.PI) / 180)
      const drawW = Math.round(srcW * scale)
      const drawH = Math.round(srcH * scale)
      ctx.drawImage(img, -drawW / 2, -drawH / 2, drawW, drawH)
      const compressed = canvas.toDataURL('image/jpeg', 0.72)
      form.images.push(compressed)
    } catch (e) {
      form.images.push(editingImage.value)
    } finally {
      cancelEditing()
    }
  }
  img.onerror = () => {
    form.images.push(editingImage.value)
    cancelEditing()
  }
  img.src = editingImage.value
}

function removeImage(idx) {
  form.images.splice(idx, 1)
}

async function save() {
  if (!form.title.trim()) {
    alert('请填写题目标题（至少一句话）')
    return
  }
  try {
    const now = Date.now()
    const payload = {
      id: form.id || `q_${now}_${Math.random().toString(16).slice(2)}`,
      subject: form.subject,
      title: form.title.trim(),
      content: form.content.trim(),
      mistakeReason: form.mistakeReason.trim(),
      status: form.status,
      questionType: form.questionType || '小题',
      aiGuideNote: form.aiGuideNote.trim(),
      images: Array.isArray(form.images) ? form.images.slice() : [],
      createdAt: form.createdAt || now,
      updatedAt: now
    }
    await saveQuestion(payload)
    await refresh()
    view.value = 'list'
  } catch (e) {
    alert('保存失败：' + (e?.message || '可能是图片太大，请减少图片数量或稍后再试'))
  }
}

async function removeCurrent(item) {
  if (!confirm('确定删除这条错题吗？')) return
  await deleteQuestion(item.id)
  await refresh()
  if (view.value === 'detail') view.value = 'list'
}

function dataUrlToUint8Array(dataUrl) {
  const parts = dataUrl.split(',')
  if (parts.length < 2) return null
  const b64 = parts[1]
  const binary = atob(b64)
  const len = binary.length
  const bytes = new Uint8Array(len)
  for (let i = 0; i < len; i++) bytes[i] = binary.charCodeAt(i)
  return bytes
}

function getImageType(dataUrl) {
  if (dataUrl.startsWith('data:image/png')) return 'png'
  if (dataUrl.startsWith('data:image/webp')) return 'jpg'
  return 'jpg'
}

async function handleExport() {
  await exportBackup()
}

async function exportWordFromList(listToExport) {
  if (!listToExport || listToExport.length === 0) {
    alert('没有可导出的错题')
    return
  }
  const children = []
  children.push(new Paragraph({ text: '贤之错题集导出', heading: HeadingLevel.TITLE }))
  children.push(new Paragraph({ text: `导出时间：${new Date().toLocaleString('zh-CN')}` }))
  children.push(new Paragraph({ text: `本次导出数量：${listToExport.length}` }))
  children.push(new Paragraph({ text: ' ' }))

  for (let i = 0; i < listToExport.length; i++) {
    const q = listToExport[i]
    const qType = q.questionType || exportLayout.value || '小题'
    children.push(new Paragraph({ text: `${i + 1}. 【${q.subject || '未分类'}】${q.title || '（无标题）'}`, heading: HeadingLevel.HEADING_2 }))
    if (exportIncludeContent.value && (q.content || '').trim()) {
      children.push(new Paragraph({ text: q.content.trim() }))
    }
    if (exportIncludeMistake.value && (q.mistakeReason || '').trim()) {
      children.push(new Paragraph({ text: '我哪里错了/卡点：' }))
      children.push(new Paragraph({ text: q.mistakeReason.trim() }))
    }
    if (exportIncludeAi.value && (q.aiGuideNote || '').trim()) {
      children.push(new Paragraph({ text: 'AI辅导记录：' }))
      children.push(new Paragraph({ text: q.aiGuideNote.trim() }))
    }
    if (exportIncludeImages.value && Array.isArray(q.images) && q.images.length > 0) {
      for (const imgUrl of q.images) {
        try {
          const bytes = dataUrlToUint8Array(imgUrl)
          if (!bytes) continue
          const type = getImageType(imgUrl)
          children.push(new Paragraph({
            children: [
              new ImageRun({
                data: bytes,
                transformation: { width: 320, height: 240 },
                type: type
              })
            ]
          }))
        } catch (e) {
          // skip failed image silently
        }
      }
    }

    if (qType === '大题' || qType === 'large') {
      children.push(new Paragraph({ text: ' ' }))
      children.push(new Paragraph({ text: ' ' }))
      children.push(new Paragraph({ text: ' ' }))
      if (i < listToExport.length - 1) {
        children.push(new Paragraph({ children: [new PageBreak()] }))
      }
    } else {
      for (let s2 = 0; s2 < 8; s2++) {
        children.push(new Paragraph({ text: ' ' }))
      }
    }
  }

  const doc = new Document({ sections: [{ children }] })
  const blob = await Packer.toBlob(doc)
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  a.href = url
  a.download = `贤之错题集-${new Date().toISOString().slice(0, 10)}.docx`
  document.body.appendChild(a)
  a.click()
  a.remove()
  URL.revokeObjectURL(url)
}

async function handleExportWord() {
  try {
    const all = await listQuestions()
    await exportWordFromList(all)
    for (const q of all) {
      const next = { ...q, exportCount: (q.exportCount || 0) + 1, updatedAt: q.updatedAt || Date.now() }
      await saveQuestion(next)
    }
    await refresh()
  } catch (e) {
    alert('导出Word失败：' + (e?.message || String(e)))
  }
}

async function handleExportSelectedWord() {
  try {
    const selected = questions.value.filter(q => selectedIds.value.has(q.id))
    if (selected.length === 0) {
      alert('请先勾选要导出的错题')
      return
    }
    await exportWordFromList(selected)
    for (const q of selected) {
      const fresh = await (async () => {
        const all = await listQuestions()
        return all.find(x => x.id === q.id) || q
      })()
      const next = { ...fresh, exportCount: (fresh.exportCount || 0) + 1, updatedAt: Date.now() }
      await saveQuestion(next)
    }
    await refresh()
  } catch (e) {
    alert('导出Word失败：' + (e?.message || String(e)))
  }
}

async function handleImport(event) {
  const file = event.target.files?.[0]
  if (!file) return
  try {
    const count = await importBackup(file)
    await refresh()
    alert(`导入完成，共写入 ${count} 条记录。`)
  } catch (e) {
    alert(`导入失败：${e.message || '文件不正确'}`)
  } finally {
    event.target.value = ''
  }
}

onMounted(refresh)
</script>

<template>
  <div class="container">
    <h1>贤之错题集</h1>
    <p class="muted">孩子可独立使用；下方每个关键步骤都有“家长视角（可折叠）”说明。数据保存在本机（离线可看）。</p>

    <div class="card" style="margin-bottom: 12px;">
      <p class="muted" style="margin: 0 0 10px;">{{ networkHint }}</p>
      <div class="toolbar">
        <button class="btn primary" @click="openNew">+ 新增错题</button>
        <button class="btn" @click="refresh" :disabled="loading">{{ loading ? '刷新中...' : '刷新列表' }}</button>
        <button class="btn" @click="makeQr">生成局域网访问二维码</button>
      </div>
      <div v-if="qrDataUrl" style="margin-top: 12px;">
        <p class="muted" style="margin: 0 0 6px;">当前地址：{{ currentUrl }}</p>
        <img :src="qrDataUrl" alt="局域网访问二维码" style="width: 220px; height: 220px; border: 1px solid #e5e7eb; border-radius: 8px;" />
        <p class="muted" style="margin: 6px 0 0;">用手机/iPad 扫码打开（需与电脑同一 Wi‑Fi，且地址为局域网 IP）。</p>
      </div>

      <details style="margin-top: 12px;">
        <summary><strong>导出 / 导入 / 打印（Word）</strong></summary>
        <div style="margin-top: 10px;">
          <div style="margin-bottom:8px;">
            <div class="muted" style="margin-bottom:4px;"><strong>Word 导出内容（每题可选）：</strong></div>
            <label style="display:inline-flex; align-items:center; gap:6px; margin-right:12px;"><input type="checkbox" v-model="exportIncludeContent" style="width:auto;" /> 题目内容/备注</label>
            <label style="display:inline-flex; align-items:center; gap:6px; margin-right:12px;"><input type="checkbox" v-model="exportIncludeMistake" style="width:auto;" /> 我哪里错了/卡点</label>
            <label style="display:inline-flex; align-items:center; gap:6px; margin-right:12px;"><input type="checkbox" v-model="exportIncludeAi" style="width:auto;" /> AI辅导记录</label>
            <label style="display:inline-flex; align-items:center; gap:6px;"><input type="checkbox" v-model="exportIncludeImages" style="width:auto;" /> 试卷照片</label>
          </div>
          <div style="margin-bottom:8px;">
            <label style="margin-top:0;">默认排版（未标记题目时使用）</label>
            <select v-model="exportLayout" style="max-width:320px;">
              <option value="small">小题：每题后留空白（约2-3题/页）</option>
              <option value="large">大题：每题单独一页（大空白）</option>
            </select>
          </div>
          <div class="toolbar" style="flex-wrap: wrap;">
            <button class="btn" @click="handleExport">导出备份(JSON)</button>
            <label class="btn" style="display:inline-flex; align-items:center; gap:6px;">
              导入备份
              <input type="file" accept="application/json" @change="handleImport" style="display:none;" />
            </label>
            <button class="btn" @click="handleExportWord">导出全部Word</button>
            <button class="btn" @click="handleExportSelectedWord">导出选中Word</button>
            <button class="btn" @click="selectAll">全选</button>
            <button class="btn" @click="clearSelection">取消选择</button>
          </div>
          <p class="muted" style="margin: 8px 0 0;">提示：先在列表勾选错题，再“导出选中Word”；导出后会增加对应题目的“导出次数”。导出的 Word 会按上面勾选项包含内容。</p>
          <ParentView title="家长视角：这一步“导出/导入备份”在做什么（不用你懂题也能看懂）">
            <p><strong>AI/系统在做什么：</strong>“导出备份”把当前设备里保存的错题打包成一个 JSON 文件，你可以手动传到 iPad/电脑再“导入备份”，实现跨设备迁移（这是当前过渡方案）。</p>
            <p><strong>不会做什么：</strong>不会自动上传到云端、不会偷偷分享给别人。文件由你自行保存和传输。</p>
            <p><strong>边界提醒：</strong>这是手动操作，不是“自动实时同步”。若两台设备都改过同一条，导入时可能覆盖较旧内容，请以你确认的版本为准。</p>
          </ParentView>
        </div>
      </details>
    </div>

    <div v-if="view === 'list'">
      <div class="card" style="margin-bottom: 12px;">
        <div style="display:grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 10px;">
          <div>
            <label style="margin-top:0;">按学科筛选</label>
            <select v-model="filterSubject">
              <option value="全部">全部学科</option>
              <option v-for="s in SUBJECTS" :key="s" :value="s">{{ s }}</option>
            </select>
          </div>
          <div>
            <label style="margin-top:0;">按状态筛选</label>
            <select v-model="filterStatus">
              <option value="全部">全部状态</option>
              <option value="待巩固">待巩固</option>
              <option value="已掌握">已掌握</option>
            </select>
          </div>
          <div>
            <label style="margin-top:0;">排序</label>
            <select v-model="sortBy">
              <option value="updatedDesc">更新时间（新到旧）</option>
              <option value="updatedAsc">更新时间（旧到新）</option>
              <option value="exportDesc">导出次数（多到少）</option>
              <option value="exportAsc">导出次数（少到多）</option>
            </select>
          </div>
        </div>
      </div>
      <div class="grid">
        <div class="card" v-if="questions.length === 0">
          <p>还没有错题，点“+ 新增错题”开始记录。</p>
        </div>
        <div class="card" v-if="questions.length > 0 && filteredQuestions.length === 0">
          <p>当前学科下没有错题。</p>
        </div>
        <div class="card list-item" v-for="item in filteredQuestions" :key="item.id">
          <div style="display:flex; gap:10px; align-items:flex-start;">
            <input type="checkbox" :checked="selectedIds.has(item.id)" @change="toggleSelect(item.id)" style="margin-top:4px; width:auto;" />
            <div>
              <div><span class="subject-tag">{{ item.subject }}</span> <strong>{{ item.title }}</strong></div>
                            <p class="muted" style="margin: 6px 0 0;">状态：{{ item.status }} ｜ 类型：{{ item.questionType || '小题' }} ｜ 导出次数：{{ item.exportCount || 0 }} ｜ 更新：{{ new Date(item.updatedAt).toLocaleString('zh-CN') }}</p>
            </div>
          </div>
          <div class="toolbar">
            <button class="btn" @click="openDetail(item)">查看</button>
            <button class="btn" @click="openEdit(item)">编辑</button>
            <button class="btn danger" @click="removeCurrent(item)">删除</button>
          </div>
        </div>
      </div>
    </div>

    <div v-else-if="view === 'edit'" class="card">
      <h2>{{ form.id ? '编辑错题' : '新增错题' }}</h2>

      <label>学科（7选1）</label>
      <select v-model="form.subject">
        <option v-for="s in SUBJECTS" :key="s" :value="s">{{ s }}</option>
      </select>
      <ParentView title="家长视角：选择学科这一步 AI/系统在做什么">
        <p><strong>在做什么：</strong>只是给这条错题打上分类标签，方便筛选和复习。不会根据学科自动提高难度。</p>
        <p><strong>不超纲说明：</strong>分类不涉及解题内容，本产品引导默认不超纲；如后续启用 AI 辅导，超纲内容需你同意后才显示。</p>
      </ParentView>

      <label>题目标题（必填）</label>
      <input v-model="form.title" placeholder="例如：一次函数图像经过点(2,3)求k" />

      <details>
        <summary><strong>题目内容/备注（可选，点击展开）</strong></summary>
        <div style="margin-top:8px;">
          <textarea v-model="form.content" placeholder="可粘贴题干文字，或写拍照后的补充说明"></textarea>
          <ParentView title="家长视角：录入题目内容这一步 AI/系统在做什么">
            <p><strong>在做什么：</strong>把你输入的文字保存在本机（离线也能保存）。可使用下方“从图片提取文字”辅助录入。</p>
            <p><strong>不做什么：</strong>不会擅自上传到陌生服务器（当前版本数据仅在本机；导出文件由你控制）。</p>
          </ParentView>
        </div>
      </details>

      <details>
        <summary><strong>试卷照片（可选，点击展开）</strong></summary>
        <div style="margin-top:8px;">
          <div class="toolbar" style="flex-wrap:wrap;">
            <label class="btn" style="display:inline-flex; align-items:center; gap:6px;">
              拍照
              <input type="file" accept="image/*" capture="environment" @change="(e)=>onPickImages(e,true)" style="display:none;" />
            </label>
            <label class="btn" style="display:inline-flex; align-items:center; gap:6px;">
              从相册选择
              <input type="file" accept="image/*" @change="(e)=>onPickImages(e,false)" style="display:none;" />
            </label>
            <button class="btn" @click="extractTextFromImages" :disabled="aiLoading || !form.images.length">从图片提取文字（AI）</button>
          </div>
          <p class="muted">提示：选择/拍照后可旋转编辑，再确认添加。图片保存在本机，导出备份(JSON)也会包含图片，文件可能变大。提取文字需要联网并已填写API Key。</p>
          <div v-if="form.images.length" style="display:flex; flex-wrap:wrap; gap:8px; margin-top:8px;">
            <div v-for="(img, idx) in form.images" :key="idx" style="position:relative;">
              <img :src="img" alt="试卷照片" style="width:120px; height:120px; object-fit:cover; border:1px solid #e5e7eb; border-radius:8px; cursor:pointer;" @click="previewImage = img" />
              <button class="btn danger" style="position:absolute; top:2px; right:2px; padding:2px 6px;" @click="removeImage(idx)">删</button>
            </div>
          </div>
        </div>
      </details>

      <div v-if="editingImage" style="position:fixed; inset:0; background:rgba(0,0,0,0.5); display:flex; align-items:center; justify-content:center; z-index:9999; padding:12px;">
        <div class="card" style="width:min(720px,100%); max-height:90vh; overflow:auto;">
          <h3 style="margin-top:0;">编辑照片</h3>
          <p class="muted">可旋转后点击“确定添加”。</p>
          <div style="display:flex; justify-content:center; background:#f1f5f9; border-radius:8px; padding:8px;">
            <img :src="editingImage" :style="{ transform: 'rotate(' + editingRotation + 'deg)', maxWidth: '100%', maxHeight: '60vh', objectFit: 'contain' }" alt="待编辑照片" />
          </div>
          <div class="toolbar" style="margin-top:12px;">
            <button class="btn" @click="rotateEditing(-90)">向左旋转90°</button>
            <button class="btn" @click="rotateEditing(90)">向右旋转90°</button>
          </div>
          <div class="toolbar" style="margin-top:12px;">
            <button class="btn primary" @click="confirmEditing">确定添加</button>
            <button class="btn" @click="cancelEditing">取消</button>
          </div>
        </div>
      </div>

      <div v-if="previewImage" style="position:fixed; inset:0; background:rgba(0,0,0,0.6); display:flex; align-items:center; justify-content:center; z-index:10000; padding:12px;" @click.self="previewImage = ''">
        <div style="position:relative; max-width:95vw; max-height:95vh;">
          <button class="btn" style="position:absolute; top:-10px; right:-10px; z-index:1;" @click="previewImage = ''">关闭</button>
          <img :src="previewImage" alt="预览图片" style="max-width:95vw; max-height:90vh; object-fit:contain; background:#fff; border-radius:8px;" @click="previewImage = ''" />
        </div>
      </div>

      <details>
        <summary><strong>我哪里错了/卡点（可选，点击展开）</strong></summary>
        <div style="margin-top:8px;">
          <textarea v-model="form.mistakeReason" placeholder="例如：审题漏看单位 / 公式记反了"></textarea>
          <ParentView title="家长视角：孩子写错因这一步 AI/系统在做什么">
            <p><strong>在做什么：</strong>保存孩子自己的话，用于复习时提醒当时卡点，鼓励主动思考。不会把这当成对孩子的评判标签。</p>
          </ParentView>
        </div>
      </details>

      <details>
        <summary><strong>AI 辅导（Deepseek，可选，点击展开）</strong></summary>
        <div class="card" style="background:#f8fafc; margin-top:8px;">
          <p class="muted" style="margin-top:0;">说明：语文/数学/英语/物理允许扩展到初中阶段；化学/道法/历史默认仅初一范围。若涉及超出允许范围，AI应先警告并征求同意。</p>
          <label style="margin-top:6px;">Deepseek API Key（保存在本机浏览器）</label>
          <input v-model="apiKey" type="password" placeholder="sk-..." />
          <div class="toolbar" style="margin-top:8px; flex-wrap:wrap;">
            <button class="btn" @click="saveApiKey">保存Key</button>
            <button class="btn" @click="askAi('guide')" :disabled="aiLoading">AI引导提问</button>
            <button class="btn" @click="askAi('hint')" :disabled="aiLoading">AI小提示</button>
            <button class="btn" @click="askAi('solve')" :disabled="aiLoading">AI讲解步骤</button>
          </div>
          <p v-if="aiLoading" class="muted">AI思考中...</p>
          <div v-if="aiResult" style="margin-top:10px;">
            <label>AI返回结果（可手动编辑后追加）</label>
            <textarea v-model="aiResult" style="min-height:140px;"></textarea>
            <div class="toolbar" style="margin-top:8px;">
              <button class="btn primary" @click="appendAiToNote">追加到“AI辅导记录”</button>
            </div>
          </div>
        </div>
      </details>

      <details>
        <summary><strong>AI 辅导记录（可选，点击展开）</strong></summary>
        <div style="margin-top:8px;">
          <textarea v-model="form.aiGuideNote" placeholder="例如：1) 先问孩子考点 2) 提示用哪个公式 3) 讲解步骤（如有超纲拓展请写明并仅在同意后记录）"></textarea>
          <ParentView title="家长视角：记录/使用 AI 辅导这一步在做什么（重点）">
            <p><strong>建议流程：</strong>先点“AI引导提问”，让孩子先思考；再“AI小提示”；孩子同意后点“AI讲解步骤”。</p>
            <p><strong>范围规则：</strong>语文/数学/英语/物理允许扩展到初中阶段；化学/道法/历史默认仅初一。若AI提示涉及超出允许范围，需你明确同意后再继续深入。</p>
            <p><strong>安全提醒：</strong>API Key 保存在本机浏览器 localStorage，仅用于调用 Deepseek。请勿在公共电脑保存。</p>
          </ParentView>
        </div>
      </details>

            <label>状态</label>
      <select v-model="form.status">
        <option value="待巩固">待巩固</option>
        <option value="已掌握">已掌握</option>
      </select>

      <label>题目类型（用于Word排版）</label>
      <select v-model="form.questionType">
        <option value="小题">小题（导出后留计算空白，约2-3题/页）</option>
        <option value="大题">大题（导出后单独一页）</option>
      </select>

      <div class="toolbar" style="margin-top: 14px;">
        <button class="btn primary" @click="save">保存</button>
        <button class="btn" @click="view = 'list'">返回</button>
      </div>
    </div>

    <div v-else-if="view === 'detail' && current" class="card">
      <h2>{{ current.title }}</h2>
            <p><span class="subject-tag">{{ current.subject }}</span> ｜ 状态：{{ current.status }} ｜ 类型：{{ current.questionType || '小题' }}</p>
      <p class="muted">创建：{{ new Date(current.createdAt).toLocaleString('zh-CN') }} ｜ 更新：{{ new Date(current.updatedAt).toLocaleString('zh-CN') }} ｜ 导出次数：{{ current.exportCount || 0 }}</p>

      <h3>题目内容/备注</h3>
      <p style="white-space: pre-wrap;">{{ current.content || '（无）' }}</p>
      <div v-if="current.images && current.images.length">
        <h3>试卷照片</h3>
        <div style="display:flex; flex-wrap:wrap; gap:8px;">
          <img v-for="(img, idx) in current.images" :key="idx" :src="img" alt="试卷照片" style="width:160px; height:160px; object-fit:cover; border:1px solid #e5e7eb; border-radius:8px; cursor:pointer;" @click="previewImage = img" />
        </div>
      </div>

      <h3>我哪里错了/卡点</h3>
      <p style="white-space: pre-wrap;">{{ current.mistakeReason || '（无）' }}</p>

      <h3>AI 辅导记录</h3>
      <p style="white-space: pre-wrap;">{{ current.aiGuideNote || '（无）' }}</p>
      <ParentView title="家长视角：怎么看这条“AI 辅导记录”">
        <p><strong>在做什么：</strong>这是你们记录下来的辅导过程（引导/提示/讲解）。建议检查是否有“超纲拓展”标注，以及是否是在你同意后加入的。</p>
        <p><strong>不超纲原则：</strong>默认应以初一范围为主；出现超纲应明确标注，避免孩子误当考试必会内容。</p>
      </ParentView>

      <div class="toolbar" style="margin-top: 14px;">
        <button class="btn" @click="openEdit(current)">编辑</button>
        <button class="btn danger" @click="removeCurrent(current)">删除</button>
        <button class="btn" @click="view = 'list'">返回列表</button>
      </div>
    </div>
  </div>
</template>
