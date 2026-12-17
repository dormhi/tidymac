import SwiftUI

/// Next to a model verdict: a yellow exclamation mark when the verdict is uncertain (it disagrees with the rules, or the
/// safety gate overruled it), a small speech bubble otherwise. Both open the feedback popover.
struct AIFeedbackButton: View {
    let verdict: BrainVerdict
    let uncertain: Bool
    let result: AIFeedback.Outcome?
    let busy: Bool
    let send: (AIFeedback.Claim, String) -> Void

    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            if busy {
                ProgressView().controlSize(.mini)
            } else if let result {
                Image(systemName: result.agrees ? "checkmark.bubble.fill" : "exclamationmark.bubble.fill")
                    .foregroundStyle(result.agrees ? Color.green : Color.orange)
            } else if uncertain {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.yellow)
            } else {
                Image(systemName: "text.bubble").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .help(uncertain
              ? L("Model burada emin değil: kurallarla aynı fikirde değil ya da güvenlik kuralı kararını değiştirdi. Geri bildirim ver.",
                  "The model isn't sure here: it disagrees with the rules, or a safety rule changed its verdict. Give feedback.",
                  "Модель здесь не уверена: она расходится с правилами, или правило безопасности изменило её решение. Оставьте отзыв.")
              : L("Modelin kararına geri bildirim ver", "Give feedback on the model's verdict", "Оставить отзыв о решении модели"))
        .popover(isPresented: $open, arrowEdge: .bottom) {
            AIFeedbackPopover(verdict: verdict, result: result, busy: busy, send: send)
        }
    }
}

private struct AIFeedbackPopover: View {
    let verdict: BrainVerdict
    let result: AIFeedback.Outcome?
    let busy: Bool
    let send: (AIFeedback.Claim, String) -> Void

    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(verdict.safeToDelete ? L("Model: silinebilir", "Model: can go", "Модель: можно удалить")
                                       : L("Model: korunmalı", "Model: keep it", "Модель: оставить"),
                  systemImage: "sparkles")
                .font(.headline)
            Text(verdict.reason).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            Text(L("Sence?", "What do you think?", "Как считаете вы?")).font(.subheadline.weight(.semibold))
            TextField(L("İstersen bir not yaz (ör. bu programı artık kullanmıyorum)", "Add a note if you like (e.g. I don't use this app any more)",
                        "Можно добавить заметку (например, я больше не пользуюсь этим приложением)"), text: $note, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...3)
            HStack {
                Button { send(.deletable, note) } label: {
                    Label(L("Gereksiz, silinebilir", "Not needed, can go", "Не нужно, можно удалить"), systemImage: "trash")
                }
                Button { send(.keep, note) } label: {
                    Label(L("Önemli, silinmesin", "Important, keep it", "Важно, не удалять"), systemImage: "hand.raised")
                }
            }
            .disabled(busy)
            if busy {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(L("Model tekrar bakıyor…", "The model is taking another look…", "Модель проверяет ещё раз…")).font(.caption)
                }
            } else if let result {
                Label(result.explanation, systemImage: result.agrees ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(result.agrees ? Color.green.readable : Color.orange.readable)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(L("Son karar her zaman senin: modelin cevabı ne olursa olsun öğeyi kendin seçebilir ya da bırakabilirsin. Kişisel ve sistem dosyaları hiçbir geri bildirimle silinebilir sayılmaz.",
                   "The final say is always yours: whatever the model answers, you can select or leave the item yourself. No feedback makes personal or system files deletable.",
                   "Последнее слово всегда за вами: что бы ни ответила модель, вы можете сами выбрать объект или оставить его. Никакой отзыв не делает личные и системные файлы удаляемыми."))
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 360)
    }
}
