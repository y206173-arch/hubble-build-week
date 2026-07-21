import SwiftUI

struct RecordsCenterView: View {
    @ObservedObject var store: DesktopSessionStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle()
                .fill(HubbleTheme.border)
                .frame(height: 1)

            if store.filteredRecords.isEmpty {
                emptyState
            } else {
                recordsList
            }
        }
        .background(HubbleTheme.panel)
        .accessibilityIdentifier("stage.RECORDS")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("RECORDS")
                        .font(.system(size: 19, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(HubbleTheme.primaryText)
                    Text("Private evidence and memory across HOME, WORLD, and ROOMS")
                        .font(.system(size: 12))
                        .foregroundStyle(HubbleTheme.secondaryText)
                }
                Spacer()
                LocalFixtureBadge()
            }

            HStack(spacing: 12) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(HubbleTheme.tertiaryText)
                    TextField("Search records and provenance", text: $store.recordsSearch)
                        .textFieldStyle(.plain)
                        .foregroundStyle(HubbleTheme.primaryText)
                        .accessibilityIdentifier("records.search")
                }
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(HubbleTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).stroke(HubbleTheme.border, lineWidth: 1) }

                ForEach(RecordFilter.allCases) { filter in
                    filterButton(filter)
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 20)
    }

    private func filterButton(_ filter: RecordFilter) -> some View {
        Button(filter.rawValue.uppercased()) {
            store.recordFilter = filter
            store.selectedRecordID = store.filteredRecords.first?.id
        }
        .font(.system(size: 10, weight: .semibold))
        .tracking(0.8)
        .foregroundStyle(store.recordFilter == filter ? Color.white : HubbleTheme.secondaryText)
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(store.recordFilter == filter ? HubbleTheme.cobalt : HubbleTheme.raised)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .buttonStyle(.plain)
        .accessibilityIdentifier("records.filter.\(filter.rawValue)")
    }

    private var recordsList: some View {
        List(selection: $store.selectedRecordID) {
            ForEach(store.filteredRecords) { record in
                recordRow(record)
                    .tag(record.id)
                    .listRowBackground(HubbleTheme.panel)
                    .listRowSeparatorTint(HubbleTheme.border)
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: false))
        .scrollContentBackground(.hidden)
        .background(HubbleTheme.panel)
        .accessibilityIdentifier("records.list")
    }

    private func recordRow(_ record: DesktopRecord) -> some View {
        HStack(spacing: 14) {
            Image(systemName: record.kind.symbol)
                .font(.system(size: 17))
                .foregroundStyle(
                    record.kind == .worldMission
                        || record.kind == .connectionReceipt
                        || record.kind == .missionResultReceipt
                        ? HubbleTheme.cobalt
                        : HubbleTheme.secondaryText
                )
                .frame(width: 28, height: 28)
                .background(HubbleTheme.raised, in: RoundedRectangle(cornerRadius: 7))

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(record.kind.label.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(HubbleTheme.tertiaryText)
                    Text(record.syncState.label)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(record.syncState == .demoSandbox ? HubbleTheme.warm : HubbleTheme.success)
                }
                Text(record.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(HubbleTheme.primaryText)
                    .lineLimit(2)
                Text(record.provenance)
                    .font(.system(size: 11))
                    .foregroundStyle(HubbleTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 7) {
                Text(record.dateLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(HubbleTheme.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(HubbleTheme.tertiaryText)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(HubbleTheme.secondaryText)
            Text("NO MATCHING LOCAL RECORDS")
                .font(.system(size: 14, weight: .semibold))
                .tracking(1.3)
                .foregroundStyle(HubbleTheme.primaryText)
            Text("Try another search or filter. No server query was made.")
                .font(.system(size: 12))
                .foregroundStyle(HubbleTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
