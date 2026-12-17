//
//  RemindersSyncService.swift
//  Momentum
//
//  Handles two-way sync between a Goal's checklist and a linked Apple Reminders list.
//

import Foundation
import EventKit
import SwiftData
import MomentumKit
import os

@MainActor
struct RemindersSyncService {
    
    private static let remindersManager = RemindersManager()
    
    /// Repeating items unticked here today, so a sync doesn't tick them again.
    private static var untickedRepeating: Set<String> = []
    
    static func list(for goal: Goal) -> EKCalendar? {
        goal.linkedRemindersListID.flatMap { remindersManager.calendar(for: $0) }
    }
    
    // MARK: - Link / Unlink
    
    /// Link a Reminders list to a goal. Replaces items from an earlier list; keeps the goal's own.
    static func linkList(
        calendarID: String,
        to goal: Goal,
        session: GoalSession?,
        context: ModelContext
    ) async throws {
        _ = try await remindersManager.requestAccess()
        let reminders = try await remindersManager.fetchReminders(in: calendarID, includeCompleted: true)
        for item in goal.checklistItems ?? [] where item.remindersIdentifier != nil {
            remove(item, from: goal, session: session, context: context)
        }
        goal.linkedRemindersListID = calendarID
        apply(reminders, to: goal, session: session, context: context)
    }
    
    /// Unlink a Reminders list from a goal. Keeps existing checklist items as standalone.
    static func unlinkList(from goal: Goal, context: ModelContext) {
        goal.linkedRemindersListID = nil
        goal.linkedRemindersLastSynced = nil
        
        // Clear reminders identifiers so items become standalone
        if let items = goal.checklistItems {
            for item in items {
                item.remindersIdentifier = nil
            }
        }
        
        context.safeSave()
    }
    
    // MARK: - Two-Way Sync
    
    /// Brings a linked goal's checklist in line with its Reminders list. Changes made here are
    /// sent to Reminders as they happen, so Reminders has the latest by the time this runs.
    static func syncIfLinked(
        goal: Goal,
        session: GoalSession?,
        context: ModelContext
    ) async {
        guard let calendarID = goal.linkedRemindersListID else { return }
        
        // Ensure the event store is connected
        if !remindersManager.isAuthorized {
            _ = try? await remindersManager.requestAccess()
        }
        guard remindersManager.isAuthorized else { return }
        
        do {
            let reminders = try await remindersManager.fetchReminders(in: calendarID, includeCompleted: true)
            // Unlinked or switched while loading.
            guard goal.linkedRemindersListID == calendarID else { return }
            apply(reminders, to: goal, session: session, context: context)
        } catch {
            AppLogger.app.error("Reminders sync failed: \(error.localizedDescription)")
        }
    }
    
    /// Open reminders become items, and ones completed today stay ticked until tomorrow.
    static func apply(
        _ reminders: [EKReminder],
        to goal: Goal,
        session: GoalSession?,
        context: ModelContext,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        let byID = Dictionary(reminders.map { ($0.calendarItemIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        func doneToday(_ reminder: EKReminder) -> Bool {
            reminder.isCompleted && reminder.completionDate.map { calendar.isDate($0, inSameDayAs: now) } == true
        }
        
        // Gone from the list, or completed on an earlier day.
        for item in goal.checklistItems ?? [] {
            guard let id = item.remindersIdentifier else { continue }
            if let reminder = byID[id], !reminder.isCompleted || doneToday(reminder) {
                let title = reminder.title ?? "Untitled"
                if item.title != title { item.title = title }
                if item.notes != reminder.notes { item.notes = reminder.notes }
            } else {
                remove(item, from: goal, session: session, context: context)
            }
        }
        
        let known = Set((goal.checklistItems ?? []).compactMap(\.remindersIdentifier))
        for reminder in reminders where !reminder.isCompleted && !known.contains(reminder.calendarItemIdentifier) {
            let item = ChecklistItem(title: reminder.title ?? "Untitled", notes: reminder.notes, goal: goal)
            item.remindersIdentifier = reminder.calendarItemIdentifier
            context.insert(item)
            if goal.checklistItems?.contains(where: { $0.id == item.id }) != true {
                goal.checklistItems = (goal.checklistItems ?? []) + [item]
            }
        }
        
        if let session {
            ChecklistV2.sync(session, context: context)
            // Completing a repeating reminder leaves a finished copy and moves the original to
            // its next date, so the original never reads as completed.
            let finishedToday = Set(reminders.filter(doneToday).compactMap(\.title))
            for tick in session.checklist ?? [] {
                guard let id = tick.checklistItem?.remindersIdentifier, let reminder = byID[id] else { continue }
                if reminder.hasRecurrenceRules {
                    if finishedToday.contains(reminder.title ?? ""), !untickedRepeating.contains(tick.id), !tick.isCompleted {
                        tick.isCompleted = true
                    }
                } else if tick.isCompleted != reminder.isCompleted {
                    tick.isCompleted = reminder.isCompleted
                }
            }
        }
        
        goal.linkedRemindersLastSynced = now
        context.safeSave()
    }
    
    /// Takes an item off the goal. Earlier days keep their record of it.
    private static func remove(_ item: ChecklistItem, from goal: Goal, session: GoalSession?, context: ModelContext) {
        if let session, let ticks = session.checklist {
            for tick in ticks where tick.checklistItem?.id == item.id { context.delete(tick) }
            session.checklist = ticks.filter { $0.checklistItem?.id != item.id }
        }
        goal.checklistItems?.removeAll { $0.id == item.id }
        if (item.sessions ?? []).contains(where: { $0.session?.id != session?.id }) {
            item.goal = nil
            item.remindersIdentifier = nil
        } else {
            context.delete(item)
        }
    }
    
    // MARK: - Changes made here
    
    /// Push a single checklist item's completion status to Reminders.
    static func pushCompletionToReminders(item: ChecklistItemSession) {
        guard let reminder = reminder(for: item.checklistItem) else { return }
        if reminder.hasRecurrenceRules {
            if item.isCompleted { untickedRepeating.remove(item.id) } else { untickedRepeating.insert(item.id) }
        }
        guard reminder.isCompleted != item.isCompleted else { return }
        reminder.isCompleted = item.isCompleted
        save(reminder)
    }
    
    /// Adds an item typed here to the goal's linked list.
    static func pushNew(_ item: ChecklistItem, goal: Goal) {
        guard let list = list(for: goal) else { return }
        let reminder = remindersManager.newReminder(title: item.title, in: list)
        if save(reminder) { item.remindersIdentifier = reminder.calendarItemIdentifier }
    }
    
    static func pushTitle(_ item: ChecklistItem) {
        guard let reminder = reminder(for: item) else { return }
        reminder.title = item.title
        save(reminder)
    }
    
    static func deleteReminder(for item: ChecklistItem) {
        guard let reminder = reminder(for: item) else { return }
        do { try remindersManager.deleteReminder(reminder) } catch {
            AppLogger.app.error("Couldn't delete reminder: \(error.localizedDescription)")
        }
    }
    
    private static func reminder(for item: ChecklistItem?) -> EKReminder? {
        guard let id = item?.remindersIdentifier, remindersManager.isAuthorized else { return nil }
        return remindersManager.fetchReminderByIdentifier(id)
    }
    
    @discardableResult
    private static func save(_ reminder: EKReminder) -> Bool {
        do { try remindersManager.saveReminder(reminder); return true } catch {
            AppLogger.app.error("Couldn't save reminder: \(error.localizedDescription)")
            return false
        }
    }
}
