<script setup>
defineProps({
  title: {
    type: String,
    default: '家长视角：这一步 AI/系统在做什么（不用你懂题也能看懂）'
  }
})
</script>

<template>
  <details class="parent-view">
    <summary>{{ title }}</summary>
    <div class="parent-view-body">
      <slot />
    </div>
  </details>
</template>

<style scoped>
.parent-view-body :deep(p) {
  margin: 8px 0;
}
.parent-view-body :deep(ul) {
  margin: 8px 0 8px 18px;
}
</style>
