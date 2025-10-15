import SwiftUI

// Добавь этот extension для форматирования даты
extension DateFormatter {
    static let shortDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter
    }()
    
    static let monthYear: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        formatter.locale = Locale(identifier: "ru_RU")
        return formatter
    }()
}

// Модель данных для цели - добавлен Hashable
struct Goal: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var description: String
    var weight: Int
    var isCompleted: Bool
    var createdAt: Date
    var period: PeriodType
    var criteria: String
    var parentGoalId: UUID? // ID родительской цели для шагов плана
    var yearlyGoalId: UUID? // ID годовой цели, к которой относится задача
    var timeSpent: Double? // Количество часов, потраченных на задачу
    var completedAt: Date? // Дата выполнения задачи
    
    init(title: String, description: String = "", weight: Int = 1, period: PeriodType = .day, criteria: String = "", parentGoalId: UUID? = nil, yearlyGoalId: UUID? = nil, timeSpent: Double? = nil) {
        self.id = UUID()
        self.title = title
        self.description = description
        self.weight = weight
        self.isCompleted = false
        self.createdAt = Date()
        self.period = period
        self.criteria = criteria
        self.parentGoalId = parentGoalId
        self.yearlyGoalId = yearlyGoalId
        self.timeSpent = timeSpent
        self.completedAt = nil
    }
}

enum PeriodType: String, CaseIterable, Codable {
    case day = "День"
    case week = "Неделя"
    case month = "Месяц"
    case year = "Год"
    case custom = "Произвольный"
}


// Менеджер для управления целями
class GoalManager: ObservableObject {
    @Published var goals: [Goal] = []
    @Published var dailyPointsTarget: Int = 10
    
    private let saveKey = "SavedGoals"
    private let targetKey = "DailyPointsTarget"
    
    init() {
        loadGoals()
        loadDailyTarget()
    }
    
    // Расчет общего прогресса за день
    var todayProgress: Int {
        let todayGoals = goals.filter { goal in
            Calendar.current.isDateInToday(goal.createdAt) && goal.period == .day && goal.parentGoalId == nil
        }
        return calculateTotalProgress(for: todayGoals)
    }
    
    var todayTotalPoints: Int {
        let todayGoals = goals.filter { goal in
            Calendar.current.isDateInToday(goal.createdAt) && goal.period == .day && goal.parentGoalId == nil
        }
        return calculateTotalPoints(for: todayGoals)
    }
    
    var isDayWon: Bool {
        todayProgress >= dailyPointsTarget
    }
    
    func goalsForPeriod(_ period: PeriodType) -> [Goal] {
        if period == .day {
            return goals.filter { goal in
                Calendar.current.isDateInToday(goal.createdAt) && goal.period == .day && goal.parentGoalId == nil
            }
        } else {
            return goals.filter { $0.period == period && $0.parentGoalId == nil }
        }
    }
    
    // Все задачи отсортированные по дате (только родительские)
    var allGoalsSortedByDate: [Goal] {
        goals.filter { $0.parentGoalId == nil }.sorted { $0.createdAt > $1.createdAt }
    }
    
    // Получить уникальные месяцы из задач
    var uniqueMonths: [Date] {
        let calendar = Calendar.current
        let months = goals.filter { $0.parentGoalId == nil }.map { goal in
            calendar.date(from: calendar.dateComponents([.year, .month], from: goal.createdAt))!
        }
        return Array(Set(months)).sorted { $0 > $1 }
    }
    
    // Задачи по месяцу
    func goalsForMonth(_ month: Date) -> [Goal] {
        let calendar = Calendar.current
        return goals.filter { goal in
            let goalMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: goal.createdAt))!
            return goalMonth == month && goal.parentGoalId == nil
        }.sorted { $0.createdAt > $1.createdAt }
    }
    
    // Получить шаги для цели
    func getSteps(for goal: Goal) -> [Goal] {
        goals.filter { $0.parentGoalId == goal.id }
    }
    
    // Расчет прогресса для цели с учетом шагов
    func calculateProgress(for goal: Goal) -> (completed: Int, total: Int, percentage: Double) {
        let steps = getSteps(for: goal)
        if steps.isEmpty {
            // Если шагов нет, считаем саму цель
            return (goal.isCompleted ? goal.weight : 0, goal.weight, goal.isCompleted ? 1.0 : 0.0)
        } else {
            // Если есть шаги, считаем прогресс по шагам
            let completedPoints = steps.filter { $0.isCompleted }.reduce(0) { $0 + $1.weight }
            let totalPoints = steps.reduce(0) { $0 + $1.weight }
            let percentage = totalPoints > 0 ? Double(completedPoints) / Double(totalPoints) : 0.0
            return (completedPoints, totalPoints, percentage)
        }
    }
    
    // Расчет общего прогресса для массива целей
    func calculateTotalProgress(for goals: [Goal]) -> Int {
        goals.reduce(0) { total, goal in
            let progress = calculateProgress(for: goal)
            return total + progress.completed
        }
    }
    
    // Расчет общего количества баллов для массива целей
    func calculateTotalPoints(for goals: [Goal]) -> Int {
        goals.reduce(0) { total, goal in
            let progress = calculateProgress(for: goal)
            return total + progress.total
        }
    }
    
    func addGoal(_ goal: Goal) {
        goals.append(goal)
        saveGoals()
    }
    
    func updateGoal(_ goal: Goal) {
        if let index = goals.firstIndex(where: { $0.id == goal.id }) {
            goals[index] = goal
            saveGoals()
        }
    }
    
    func deleteGoal(_ goal: Goal) {
        // Удаляем цель и все ее шаги
        goals.removeAll { $0.id == goal.id || $0.parentGoalId == goal.id }
        saveGoals()
    }
    
    func setDailyTarget(_ target: Int) {
        dailyPointsTarget = target
        UserDefaults.standard.set(target, forKey: targetKey)
    }
    
    private func saveGoals() {
        if let encoded = try? JSONEncoder().encode(goals) {
            UserDefaults.standard.set(encoded, forKey: saveKey)
        }
    }
    
    private func loadGoals() {
        if let data = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([Goal].self, from: data) {
            goals = decoded
        }
    }
    // Получить все годовые цели
    func getYearlyGoals() -> [Goal] {
        goals.filter { $0.period == .year && $0.parentGoalId == nil }
    }
    
    // Получить задачи, связанные с годовой целью
    func getTasksForYearlyGoal(_ yearlyGoal: Goal) -> [Goal] {
        goals.filter { $0.yearlyGoalId == yearlyGoal.id }
    }
    
    // Получить прогресс по годовой цели
    func getYearlyGoalProgress(_ yearlyGoal: Goal) -> (completed: Int, total: Int, percentage: Double, totalTime: Double) {
        let tasks = getTasksForYearlyGoal(yearlyGoal)
        let completedTasks = tasks.filter { $0.isCompleted }
        let totalPoints = tasks.reduce(0) { $0 + $1.weight }
        let completedPoints = completedTasks.reduce(0) { $0 + $1.weight }
        let totalTime = completedTasks.reduce(0.0) { $0 + ($1.timeSpent ?? 0.0) }
        let percentage = totalPoints > 0 ? Double(completedPoints) / Double(totalPoints) : 0.0
        
        return (completedPoints, totalPoints, percentage, totalTime)
    }
    
    private func loadDailyTarget() {
        dailyPointsTarget = UserDefaults.standard.integer(forKey: targetKey)
        if dailyPointsTarget == 0 {
            dailyPointsTarget = 10
        }
    }
}

// Главный экран приложения
struct ContentView: View {
    @StateObject private var goalManager = GoalManager()
    @State private var selectedTab = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            // Вкладка 1: Daily
            DailyTabView()
                .tabItem {
                    Image(systemName: "sun.max.fill")
                    Text("Daily")
                }
                .tag(0)
            
            // Вкладка 2: Цели
            GoalsTabView()
                .tabItem {
                    Image(systemName: "checklist")
                    Text("Цели")
                }
                .tag(1)
            
            // Вкладка 3: Отчеты
            ReportsTabView()
                .tabItem {
                    Image(systemName: "chart.bar.fill")
                    Text("Отчеты")
                }
                .tag(2)
            
            // Вкладка 4: Материалы
            MaterialsTabView()
                .tabItem {
                    Image(systemName: "book.fill")
                    Text("Материалы")
                }
                .tag(3)
        }
        .environmentObject(goalManager)
        .accentColor(.blue)
    }
}

// Вкладка Daily
struct DailyTabView: View {
    @EnvironmentObject var goalManager: GoalManager
    @State private var showingAddGoal = false
    @State private var editingGoal: Goal?
    @State private var showingTargetAlert = false
    @State private var newTarget = ""
    @State private var showingHistory = false
    @State private var isRefreshing = false
    @State private var selectedDate = Date()
    
    var todayGoals: [Goal] {
        goalManager.goals.filter { goal in
            Calendar.current.isDate(goal.createdAt, inSameDayAs: selectedDate) && 
            goal.period == .day && 
            goal.parentGoalId == nil
        }
    }
    
    var hasTasks: Bool {
        !todayGoals.isEmpty
    }
    
    // Сумма всех баллов по задачам на выбранный день
    var totalPossiblePoints: Int {
        goalManager.calculateTotalPoints(for: todayGoals)
    }
    
    // Прогресс за выбранный день
    var selectedDateProgress: Int {
        goalManager.calculateTotalProgress(for: todayGoals)
    }
    
    // Целевое количество баллов для победы (процент от общей суммы)
    var targetPoints: Int {
        guard totalPossiblePoints > 0 else { return 0 }
        return Int(Double(totalPossiblePoints) * Double(goalManager.dailyPointsTarget) / 100.0)
    }
    
    // День выигран только если есть задачи И прогресс достиг цели
    var isDayWon: Bool {
        guard totalPossiblePoints > 0 else { return false }
        return selectedDateProgress >= targetPoints
    }
    
    var progressPercentage: Double {
        guard totalPossiblePoints > 0 else { return 0 }
        return Double(selectedDateProgress) / Double(totalPossiblePoints)
    }
    
    // Проверка доступности кнопок навигации по дням
    var canGoToYesterday: Bool {
        !Calendar.current.isDateInYesterday(selectedDate) && !Calendar.current.isDate(selectedDate, inSameDayAs: Date().addingTimeInterval(-86400))
    }
    
    var canGoToTomorrow: Bool {
        !Calendar.current.isDateInTomorrow(selectedDate) && !Calendar.current.isDate(selectedDate, inSameDayAs: Date().addingTimeInterval(86400))
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Улучшенная шапка с прогрессом и навигацией по дням
                VStack(spacing: 20) {
                    // Навигация по дням
                    HStack {
                        Button(action: goToYesterday) {
                            HStack {
                                Image(systemName: "chevron.left")
                                Text("Вчера")
                            }
                            .font(.subheadline)
                            .foregroundColor(canGoToYesterday ? .blue : .gray)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(8)
                        }
                        .disabled(!canGoToYesterday)
                        
                        Spacer()
                        
                        VStack(alignment: .center, spacing: 4) {
                            Text(getDateTitle(selectedDate))
                                .font(.largeTitle)
                                .fontWeight(.bold)
                            
                            Text(selectedDate, style: .date)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Button(action: goToTomorrow) {
                            HStack {
                                Text("Завтра")
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline)
                            .foregroundColor(canGoToTomorrow ? .blue : .gray)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.blue.opacity(0.1))
                            .cornerRadius(8)
                        }
                        .disabled(!canGoToTomorrow)
                    }
                    .padding(.horizontal)
                    
                    // Кнопка истории
                    HStack {
                        Spacer()
                        Button(action: { showingHistory = true }) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.title3)
                                .foregroundColor(.blue)
                                .padding(10)
                                .background(Color.blue.opacity(0.1))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.horizontal)
                    
                    // Улучшенный прогресс-бар
                    VStack(spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Прогресс дня")
                                    .font(.headline)
                                    .foregroundColor(.primary)
                                
                                if totalPossiblePoints > 0 {
                                    Text("\(selectedDateProgress)/\(totalPossiblePoints) баллов")
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                        .foregroundColor(isDayWon ? .green : .primary)
                                } else {
                                    // Пустое место вместо дублирующего текста
                                    Text(" ")
                                        .font(.title3)
                                        .fontWeight(.semibold)
                                }
                            }
                            
                            Spacer()
                            
                            // Круговой индикатор прогресса
                            ZStack {
                                Circle()
                                    .stroke(Color(.systemGray5), lineWidth: 6)
                                    .frame(width: 60, height: 60)
                                
                                if totalPossiblePoints > 0 {
                                    Circle()
                                        .trim(from: 0, to: progressPercentage)
                                        .stroke(
                                            isDayWon ? Color.green : Color.blue,
                                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                                        )
                                        .frame(width: 60, height: 60)
                                        .rotationEffect(.degrees(-90))
                                        .animation(.easeInOut, value: progressPercentage)
                                    
                                    Text("\(Int(progressPercentage * 100))%")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                } else {
                                    Text("0%")
                                        .font(.caption)
                                        .fontWeight(.bold)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        
                        // Линейный прогресс-бар
                        if totalPossiblePoints > 0 {
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    // Фон прогресс-бара
                                    RoundedRectangle(cornerRadius: 8)
                                        .frame(width: geometry.size.width, height: 16)
                                        .foregroundColor(Color(.systemGray5))
                                    
                                    // Прогресс
                                    RoundedRectangle(cornerRadius: 8)
                                        .frame(
                                            width: min(
                                                CGFloat(progressPercentage) * geometry.size.width,
                                                geometry.size.width
                                            ),
                                            height: 16
                                        )
                                        .foregroundColor(isDayWon ? .green : .blue)
                                        .animation(.easeInOut(duration: 0.8), value: progressPercentage)
                                    
                                    // Целевая линия
                                    if !isDayWon && targetPoints > 0 {
                                        Rectangle()
                                            .frame(width: 2, height: 20)
                                            .foregroundColor(.orange)
                                            .position(
                                                x: CGFloat(targetPoints) / CGFloat(totalPossiblePoints) * geometry.size.width,
                                                y: 8
                                            )
                                    }
                                }
                            }
                            .frame(height: 16)
                        }
                        
                        // Статус дня
                        HStack {
                            if !hasTasks {
                                // Нет задач вообще
                                HStack {
                                    Image(systemName: "plus.circle")
                                        .foregroundColor(.blue)
                                        .font(.title3)
                                    VStack(alignment: .leading) {
                                        Text("Добавьте первую задачу")
                                            .font(.headline)
                                            .foregroundColor(.blue)
                                        Text("Начните отслеживать свой прогресс")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            } else if totalPossiblePoints == 0 {
                                // Есть задачи, но все с весом 0 баллов
                                HStack {
                                    Image(systemName: "exclamationmark.triangle")
                                        .foregroundColor(.orange)
                                        .font(.title3)
                                    VStack(alignment: .leading) {
                                        Text("Цели не выполнены")
                                            .font(.headline)
                                            .foregroundColor(.orange)
                                        Text("Задачи есть, но у них 0 баллов")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            } else if isDayWon {
                                // День выигран
                                HStack {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.title3)
                                    VStack(alignment: .leading) {
                                        Text("День завершен!")
                                            .font(.headline)
                                            .foregroundColor(.green)
                                        Text("\(goalManager.dailyPointsTarget)% цели достигнуто")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            } else {
                                // Есть задачи, день не выигран
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Цель: \(targetPoints) баллов")
                                        .font(.subheadline)
                                        .foregroundColor(.primary)
                                    
                                    if targetPoints > selectedDateProgress {
                                        Text("Осталось: \(targetPoints - selectedDateProgress) баллов")
                                            .font(.caption)
                                            .foregroundColor(.orange)
                                            .fontWeight(.medium)
                                    }
                                }
                            }
                            Spacer()
                            
                            // Кнопка настройки цели - ВСЕГДА видна если есть задачи
                            if hasTasks {
                                Button(action: {
                                    newTarget = "\(goalManager.dailyPointsTarget)"
                                    showingTargetAlert = true
                                }) {
                                    Image(systemName: "target")
                                        .font(.caption)
                                        .foregroundColor(.blue)
                                        .padding(6)
                                        .background(Color.blue.opacity(0.1))
                                        .clipShape(Circle())
                                }
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.systemBackground))
                            .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
                    )
                    .padding(.horizontal)
                }
                .padding(.top, 20)
                .padding(.bottom, 16)
                
                // Заголовок списка задач
                if !todayGoals.isEmpty {
                    HStack {
                        Text("Задачи на \(getDateTitle(selectedDate))")
                            .font(.title2)
                            .fontWeight(.semibold)
                        Spacer()
                        Text("\(todayGoals.count)")
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal)
                }
                
                // Список задач на выбранный день
                if todayGoals.isEmpty {
                    VStack(spacing: 24) {
                        Image(systemName: "checklist")
                            .font(.system(size: 70))
                            .foregroundColor(.secondary)
                            .opacity(0.7)
                        
                        VStack(spacing: 12) {
                            Text("Пока нет задач на \(getDateTitle(selectedDate))")
                                .font(.title2)
                                .fontWeight(.medium)
                                .foregroundColor(.primary)
                            
                            Text("Добавьте первую задачу чтобы начать отслеживать прогресс")
                                .font(.body)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 40)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(todayGoals) { goal in
                            ExpandableGoalRowView(goal: goal, onEdit: { editingGoal = $0 })
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(PlainListStyle())
                    .refreshable {
                        // Обновление данных
                        await refreshData()
                    }
                }
                
                Spacer()
                
                // Улучшенная нижняя панель с кнопками
                VStack(spacing: 16) {
                    // Кнопка добавления задачи
                    Button(action: { showingAddGoal = true }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.title2)
                            Text("Добавить задачу")
                                .font(.headline)
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(
                            LinearGradient(
                                colors: [Color.blue, Color.blue.opacity(0.8)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(16)
                        .shadow(color: .blue.opacity(0.3), radius: 8, x: 0, y: 4)
                    }
                    .padding(.horizontal)
                    
                    // Информация о цели дня - ВСЕГДА отображается, даже если нет задач
                    Button(action: {
                        newTarget = "\(goalManager.dailyPointsTarget)"
                        showingTargetAlert = true
                    }) {
                        HStack {
                            Image(systemName: "flag.fill")
                                .foregroundColor(.blue)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Цель дня")
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                    .foregroundColor(.primary)
                                Text("\(goalManager.dailyPointsTarget)% от всех баллов")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.gray)
                        }
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }
                .background(Color(.systemBackground))
            }
            .overlay(
                Group {
                    if isRefreshing {
                        ProgressView()
                            .scaleEffect(1.2)
                            .padding()
                            .background(Color(.systemBackground))
                            .cornerRadius(10)
                            .shadow(radius: 5)
                    }
                }
            )
            .navigationBarHidden(true)
            .sheet(isPresented: $showingAddGoal) {
                AddGoalView(period: .day, selectedDate: selectedDate)
            }
            .sheet(isPresented: $showingHistory) {
                HistoryView()
            }
            .sheet(item: $editingGoal) { goal in
                EditGoalView(goal: goal)
            }
            .alert("Настройка цели дня", isPresented: $showingTargetAlert) {
                TextField("Процент для победы", text: $newTarget)
                    .keyboardType(.numberPad)
                
                Button("Отмена", role: .cancel) { }
                Button("Сохранить") {
                    if let target = Int(newTarget), target >= 0 && target <= 100 {
                        goalManager.setDailyTarget(target)
                    }
                }
            } message: {
                Text("Установите процент от общего количества баллов, необходимый для победы в день (0-100)")
            }
        }
    }
    
    private func refreshData() async {
        isRefreshing = true
        // Имитация загрузки данных
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        isRefreshing = false
    }
    
    private func goToYesterday() {
        withAnimation(.easeInOut(duration: 0.3)) {
            selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
        }
    }
    
    private func goToTomorrow() {
        withAnimation(.easeInOut(duration: 0.3)) {
            selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
        }
    }
    
    private func getDateTitle(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "Сегодня"
        } else if Calendar.current.isDateInYesterday(date) {
            return "Вчера"
        } else if Calendar.current.isDateInTomorrow(date) {
            return "Завтра"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "d MMMM"
            formatter.locale = Locale(identifier: "ru_RU")
            return formatter.string(from: date)
        }
    }
}

// Экран истории задач
struct HistoryView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    @State private var expandedDays: Set<Date> = []
    
    // Группируем задачи по дням
    var tasksByDay: [Date: [Goal]] {
        Dictionary(grouping: goalManager.allGoalsSortedByDate) { goal in
            Calendar.current.startOfDay(for: goal.createdAt)
        }
    }
    
    // Отсортированные дни (от новых к старым)
    var sortedDays: [Date] {
        tasksByDay.keys.sorted { $0 > $1 }
    }
    
    var body: some View {
        NavigationView {
            VStack {
                if goalManager.allGoalsSortedByDate.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        
                        Text("История пуста")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        
                        Text("Задачи появятся здесь после их создания")
                            .font(.body)
                            .foregroundColor(.gray)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(sortedDays, id: \.self) { day in
                                DayHistoryCard(
                                    day: day,
                                    tasks: tasksByDay[day] ?? [],
                                    isExpanded: expandedDays.contains(day),
                                    onTap: {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            if expandedDays.contains(day) {
                                                expandedDays.remove(day)
                                            } else {
                                                expandedDays.insert(day)
                                            }
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                    }
                }
            }
            .navigationTitle("История задач")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}

// Карточка дня с задачами
struct DayHistoryCard: View {
    let day: Date
    let tasks: [Goal]
    let isExpanded: Bool
    let onTap: () -> Void
    
    @State private var isHovered = false
    
    // Подсчитываем статистику по дню
    var completedTasks: Int {
        tasks.filter { $0.isCompleted }.count
    }
    
    var totalPoints: Int {
        tasks.reduce(0) { $0 + $1.weight }
    }
    
    var earnedPoints: Int {
        tasks.filter { $0.isCompleted }.reduce(0) { $0 + $1.weight }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Заголовок карточки
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(formattedDate(day))
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(.green)
                            Text("\(completedTasks)/\(tasks.count)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill")
                                .font(.caption)
                                .foregroundColor(.orange)
                            Text("\(earnedPoints)/\(totalPoints)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
                Spacer()
                
                // Индикатор раскрытия
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    .animation(.easeInOut(duration: 0.2), value: isExpanded)
            }
            .padding()
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .onHover { hovering in
                withAnimation(.easeInOut(duration: 0.2)) {
                    isHovered = hovering
                }
            }
            
            // Выпадающий список задач
            if isExpanded {
                VStack(spacing: 0) {
                    Rectangle()
                        .frame(height: 1)
                        .foregroundColor(Color(.systemGray5))
                        .padding(.horizontal)
                    
                    LazyVStack(spacing: 0) {
                        ForEach(tasks) { task in
                            HistoryTaskRow(task: task)
                                .padding(.horizontal)
                                .padding(.vertical, 8)
                            
                            if task.id != tasks.last?.id {
                                Rectangle()
                                    .frame(height: 1)
                                    .foregroundColor(Color(.systemGray6))
                                    .padding(.leading, 16)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.systemBackground))
                .shadow(
                    color: isHovered ? 
                        .black.opacity(0.1) : .black.opacity(0.05),
                    radius: isHovered ? 8 : 4,
                    x: 0,
                    y: isHovered ? 4 : 2
                )
        )
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
    }
    
    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            return "Сегодня"
        } else if Calendar.current.isDateInYesterday(date) {
            return "Вчера"
        } else {
            formatter.dateFormat = "d MMMM yyyy"
            formatter.locale = Locale(identifier: "ru_RU")
            return formatter.string(from: date)
        }
    }
}

// Строка задачи в истории
struct HistoryTaskRow: View {
    let task: Goal
    
    @EnvironmentObject var goalManager: GoalManager
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Статус выполнения
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18))
                .foregroundColor(task.isCompleted ? .green : .gray)
                .padding(.top, 2)
            
            VStack(alignment: .leading, spacing: 6) {
                // Заголовок задачи
                Text(task.title)
                    .font(.body)
                    .foregroundColor(task.isCompleted ? .gray : .primary)
                    .strikethrough(task.isCompleted)
                
                // Показываем, если это шаг плана
                if let parentGoalId = task.parentGoalId,
                   let parentGoal = goalManager.goals.first(where: { $0.id == parentGoalId }) {
                    Text("Шаг плана: \(parentGoal.title)")
                        .font(.caption)
                        .foregroundColor(.blue)
                        .italic()
                }
                
                // Критерии выполнения
                if !task.criteria.isEmpty {
                    Text("Критерии: \(task.criteria)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                
                // Дополнительная информация
                HStack(spacing: 12) {
                    // Вес задачи
                    HStack(spacing: 4) {
                        Image(systemName: "scalemass.fill")
                            .font(.caption2)
                            .foregroundColor(.blue)
                        Text("\(task.weight) баллов")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.1))
                    .cornerRadius(4)
                    
                    // Период
                    HStack(spacing: 4) {
                        Image(systemName: periodIcon)
                            .font(.caption2)
                            .foregroundColor(.orange)
                        Text(task.period.rawValue)
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.1))
                    .cornerRadius(4)
                    
                    // Время создания
                    Text(formattedTime)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
        }
        .contentShape(Rectangle())
    }
    
    private var periodIcon: String {
        switch task.period {
        case .day: return "sun.max.fill"
        case .week: return "calendar.circle.fill"
        case .month: return "calendar"
        case .year: return "calendar.badge.clock"
        default: return "flag.fill"
        }
    }
    
    private var formattedTime: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: task.createdAt)
    }
}
// ОБНОВЛЕННАЯ СТРОКА ЦЕЛИ С ВОЗМОЖНОСТЬЮ РАСКРЫТИЯ
struct ExpandableGoalRowView: View {
    let goal: Goal
    let onEdit: (Goal) -> Void
    @EnvironmentObject var goalManager: GoalManager
    @State private var isExpanded = false
    
    var steps: [Goal] {
        goalManager.getSteps(for: goal)
    }
    
    var progress: (completed: Int, total: Int, percentage: Double) {
        goalManager.calculateProgress(for: goal)
    }
    
    var hasSteps: Bool {
        !steps.isEmpty
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Основная строка цели
            HStack(spacing: 16) {
                // Чекбокс выполнения
                Button(action: { 
                    toggleCompletion()
                }) {
                    ZStack {
                        Circle()
                            .fill(goal.isCompleted ? Color.green : Color.clear)
                            .frame(width: 28, height: 28)
                        
                        Circle()
                            .stroke(goal.isCompleted ? Color.green : Color.gray, lineWidth: 2)
                            .frame(width: 28, height: 28)
                        
                        if goal.isCompleted {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                        }
                    }
                }
                .buttonStyle(BorderlessButtonStyle())
                
                // Основной контент
                VStack(alignment: .leading, spacing: 6) {
                    Text(goal.title)
                        .font(.headline)
                        .strikethrough(goal.isCompleted)
                        .foregroundColor(goal.isCompleted ? .gray : .primary)
                        .lineLimit(2)
                    
                    if !goal.criteria.isEmpty {
                        Text("Критерии: \(goal.criteria)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    
                    VStack(alignment: .leading, spacing: 6) {
                        Text(goal.title)
                            .font(.headline)
                            .strikethrough(goal.isCompleted)
                            .foregroundColor(goal.isCompleted ? .gray : .primary)
                            .lineLimit(2)
                        
                        // Показываем годовую цель, если есть
                        if let yearlyGoalId = goal.yearlyGoalId,
                           let yearlyGoal = goalManager.goals.first(where: { $0.id == yearlyGoalId }) {
                            HStack(spacing: 4) {
                                Image(systemName: "target")
                                    .font(.caption2)
                                    .foregroundColor(.purple)
                                Text(yearlyGoal.title)
                                    .font(.caption)
                                    .foregroundColor(.purple)
                                    .lineLimit(1)
                            }
                        }
                        
                        if !goal.criteria.isEmpty {
                            Text("Критерии: \(goal.criteria)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        
                        // Показываем затраченное время, если есть
                        if let timeSpent = goal.timeSpent, timeSpent > 0 {
                            HStack(spacing: 4) {
                                Image(systemName: "clock")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                                Text("\(timeSpent, specifier: "%.1f") ч")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                        }
                        
                        // Прогресс по шагам
                        if hasSteps {
                            HStack(spacing: 8) {
                                Text("\(progress.completed)/\(progress.total) баллов")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                
                                GeometryReader { geometry in
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 2)
                                            .frame(width: geometry.size.width, height: 4)
                                            .foregroundColor(Color(.systemGray4))
                                        
                                        RoundedRectangle(cornerRadius: 2)
                                            .frame(width: progress.percentage * geometry.size.width, height: 4)
                                            .foregroundColor(.blue)
                                    }
                                }
                                .frame(width: 60, height: 4)
                                
                                Text("\(Int(progress.percentage * 100))%")
                                    .font(.caption2)
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    // Баллы цели
                    Text("\(goal.weight)")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle()
                                .fill(goal.isCompleted ? Color.green : Color.blue)
                        )
                    
                    // Индикатор шагов
                    if hasSteps {
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                isExpanded.toggle()
                            }
                        }) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.gray)
                                .padding(4)
                        }
                        .buttonStyle(BorderlessButtonStyle())
                    }
                }
                
                // Кнопка редактирования
                Button(action: { 
                    onEdit(goal)
                }) {
                    Image(systemName: "pencil.circle.fill")
                        .font(.title3)
                        .foregroundColor(.blue.opacity(0.7))
                }
                .buttonStyle(BorderlessButtonStyle())
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            
            // Вложенные шаги
            if isExpanded && hasSteps {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(steps) { step in
                        StepRowView(step: step)
                            .padding(.leading, 44) // Отступ для вложенности
                            .padding(.trailing, 16)
                    }
                }
                .padding(.vertical, 8)
                .background(Color(.systemGray6).opacity(0.5))
                .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }
        }
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .contentShape(Rectangle())
    }
    
    private func toggleCompletion() {
        var updatedGoal = goal
        updatedGoal.isCompleted.toggle()
        goalManager.updateGoal(updatedGoal)
    }
}
// Строка шага
struct StepRowView: View {
    let step: Goal
    @EnvironmentObject var goalManager: GoalManager
    @State private var isCompleted: Bool
    
    init(step: Goal) {
        self.step = step
        self._isCompleted = State(initialValue: step.isCompleted)
    }
    
    var body: some View {
        HStack(spacing: 12) {
            // Чекбокс шага
            Button(action: {
                toggleStepCompletion()
            }) {
                ZStack {
                    Circle()
                        .fill(isCompleted ? Color.blue : Color.clear)
                        .frame(width: 20, height: 20)
                    
                    Circle()
                        .stroke(isCompleted ? Color.blue : Color.gray, lineWidth: 1.5)
                        .frame(width: 20, height: 20)
                    
                    if isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(BorderlessButtonStyle())
            
            // Контент шага
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.subheadline)
                    .strikethrough(isCompleted)
                    .foregroundColor(isCompleted ? .gray : .primary)
                
                if !step.criteria.isEmpty {
                    Text("Критерии: \(step.criteria)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Баллы шага
            Text("\(step.weight)")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isCompleted ? Color.blue : Color.orange)
                )
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(Color(.systemBackground))
        .cornerRadius(8)
    }
    
    private func toggleStepCompletion() {
        var updatedStep = step
        updatedStep.isCompleted.toggle()
        isCompleted.toggle()
        goalManager.updateGoal(updatedStep)
    }
}

/// Вкладка целей - УПРОЩЕННАЯ ВЕРСИЯ БЕЗ КНОПКИ СОЗДАНИЯ ПЛАНА
struct GoalsTabView: View {
    @EnvironmentObject var goalManager: GoalManager
    @State private var selectedPeriod: PeriodType = .week
    @State private var showingPeriodDetail = false
    @State private var showingAddCustomPeriod = false
    @State private var hoveredPeriod: PeriodType? = nil
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Увеличенный заголовок
                VStack(alignment: .leading, spacing: 8) {
                    Text("Цели")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .padding(.horizontal)
                    
                    Text("Выберите период для просмотра целей")
                        .font(.body)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                }
                .padding(.top, 30)
                .padding(.bottom, 25)
                
                List {
                    // Неделя
                    Section {
                        PeriodRow(
                            period: .week,
                            title: "Неделя",
                            goals: goalManager.goalsForPeriod(.week),
                            isHovered: hoveredPeriod == .week,
                            action: {
                                selectedPeriod = .week
                                showingPeriodDetail = true
                            },
                            onHover: { hovering in
                                hoveredPeriod = hovering ? .week : nil
                            }
                        )
                    } header: {
                        Text("Стандартные периоды")
                            .font(.headline)
                            .fontWeight(.semibold)
                    }
                    
                    // Месяц
                    Section {
                        PeriodRow(
                            period: .month,
                            title: "Месяц",
                            goals: goalManager.goalsForPeriod(.month),
                            isHovered: hoveredPeriod == .month,
                            action: {
                                selectedPeriod = .month
                                showingPeriodDetail = true
                            },
                            onHover: { hovering in
                                hoveredPeriod = hovering ? .month : nil
                            }
                        )
                    }
                    
                    // Год
                    Section {
                        PeriodRow(
                            period: .year,
                            title: "Год",
                            goals: goalManager.goalsForPeriod(.year),
                            isHovered: hoveredPeriod == .year,
                            action: {
                                selectedPeriod = .year
                                showingPeriodDetail = true
                            },
                            onHover: { hovering in
                                hoveredPeriod = hovering ? .year : nil
                            }
                        )
                    }
                    
                    // Произвольный период
                    Section {
                        PeriodRow(
                            period: .custom,
                            title: "Произвольный",
                            goals: goalManager.goalsForPeriod(.custom),
                            isHovered: hoveredPeriod == .custom,
                            action: {
                                selectedPeriod = .custom
                                showingPeriodDetail = true
                            },
                            onHover: { hovering in
                                hoveredPeriod = hovering ? .custom : nil
                            }
                        )
                    } header: {
                        Text("Произвольные цели")
                            .font(.headline)
                            .fontWeight(.semibold)
                    }
                }
                .listStyle(GroupedListStyle())
                
                Spacer()
                
                // Кнопка добавить свой период
                VStack(spacing: 0) {
                    Button(action: { 
                        showingAddCustomPeriod = true
                    }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                            Text("Добавить свой период")
                                .fontWeight(.semibold)
                                .font(.title3)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(Color.blue)
                        .cornerRadius(16)
                        .padding(.horizontal)
                    }
                    .padding(.top, 25)
                    .padding(.bottom, 35)
                }
            }
            .sheet(isPresented: $showingPeriodDetail) {
                PeriodDetailView(period: selectedPeriod)
            }
            .sheet(isPresented: $showingAddCustomPeriod) {
                AddCustomPeriodView()
            }
        }
    }
}

// УПРОЩЕННАЯ СТРОКА ПЕРИОДА БЕЗ КНОПКИ СОЗДАНИЯ ПЛАНА
struct PeriodRow: View {
    let period: PeriodType
    let title: String
    let goals: [Goal]
    let isHovered: Bool
    let action: () -> Void
    let onHover: (Bool) -> Void
    
    @EnvironmentObject var goalManager: GoalManager
    
    var completedGoals: Int {
        goals.filter { goal in
            let progress = goalManager.calculateProgress(for: goal)
            return progress.percentage >= 1.0
        }.count
    }
    
    var totalPoints: Int {
        goalManager.calculateTotalPoints(for: goals)
    }
    
    var earnedPoints: Int {
        goalManager.calculateTotalProgress(for: goals)
    }
    
    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.title3)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    if !goals.isEmpty {
                        HStack(spacing: 16) {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.caption2)
                                    .foregroundColor(.green)
                                Text("\(completedGoals)/\(goals.count)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            HStack(spacing: 4) {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundColor(.orange)
                                Text("\(earnedPoints)/\(totalPoints)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    } else {
                        Text("Нет задач")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.gray)
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isHovered ? Color.blue.opacity(0.1) : Color.clear)
                    .animation(.easeInOut(duration: 0.2), value: isHovered)
            )
            .scaleEffect(isHovered ? 1.02 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isHovered)
        }
        .buttonStyle(PlainButtonStyle())
        .onHover { hovering in
            onHover(hovering)
        }
    }
}
// Обновленная детальная страница периода с возможностью создания плана для каждой цели
struct PeriodDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    
    let period: PeriodType
    @State private var showingAddGoal = false
    @State private var editingGoal: Goal?
    @State private var showingPlanCreatorForGoal: Goal? = nil
    @State private var showingGeneralPlanCreator = false
    
    var periodGoals: [Goal] {
        goalManager.goalsForPeriod(period)
    }
    
    var periodTitle: String {
        period.rawValue
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Статистика периода
                if !periodGoals.isEmpty {
                    VStack(spacing: 12) {
                        HStack {
                            StatView(
                                title: "Всего задач",
                                value: "\(periodGoals.count)",
                                icon: "checklist",
                                color: .blue
                            )
                            
                            StatView(
                                title: "Выполнено",
                                value: "\(completedGoals)",
                                icon: "checkmark.circle.fill",
                                color: .green
                            )
                            
                            StatView(
                                title: "Баллы",
                                value: "\(earnedPoints)/\(totalPoints)",
                                icon: "star.fill",
                                color: .orange
                            )
                        }
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(12)
                    .padding(.horizontal)
                }
                
                // Список задач периода
                if periodGoals.isEmpty {
                    VStack(spacing: 20) {
                        Image(systemName: "checklist")
                            .font(.system(size: 60))
                            .foregroundColor(.secondary)
                        
                        VStack(spacing: 8) {
                            Text("Нет задач")
                                .font(.title2)
                                .fontWeight(.medium)
                            
                            Text("Добавьте первую задачу")
                                .font(.body)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(periodGoals) { goal in
                            VStack(spacing: 8) {
                                ExpandableGoalRowView(goal: goal, onEdit: { editingGoal = $0 })
                                
                                // Кнопка создания плана для конкретной цели
                                Button(action: {
                                    showingPlanCreatorForGoal = goal
                                }) {
                                    HStack {
                                        Image(systemName: "chart.line.uptrend.xyaxis")
                                            .font(.caption2)
                                            .foregroundColor(.green)
                                        
                                        Text("Создать план для этой цели")
                                            .font(.caption)
                                            .fontWeight(.medium)
                                            .foregroundColor(.green)
                                        
                                        Spacer()
                                        
                                        Image(systemName: "plus.circle.fill")
                                            .font(.caption2)
                                            .foregroundColor(.green)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.green.opacity(0.1))
                                    .cornerRadius(6)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .padding(.horizontal, 8)
                                .padding(.bottom, 8)
                            }
                            .background(Color(.systemBackground))
                            .cornerRadius(12)
                            .listRowInsets(EdgeInsets())
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(PlainListStyle())
                }
                
                Spacer()
                
                // Кнопка добавления задачи внизу
                VStack(spacing: 12) {
                    Button(action: { showingAddGoal = true }) {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                            Text("Добавить задачу")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .cornerRadius(12)
                    }
                    
                    if !periodGoals.isEmpty {
                        Button(action: {
                            showingGeneralPlanCreator = true
                        }) {
                            HStack {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                Text("Создать общий план для периода")
                                    .fontWeight(.semibold)
                            }
                            .foregroundColor(.green)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.green.opacity(0.1))
                            .cornerRadius(12)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 20)
            }
            .navigationTitle(periodTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Назад") { dismiss() }
                }
            }
            .sheet(isPresented: $showingAddGoal) {
                AddGoalView(period: period, selectedDate: nil)
            }
            .sheet(item: $editingGoal) { goal in
                EditGoalView(goal: goal)
            }
            .sheet(item: $showingPlanCreatorForGoal) { goal in
                PlanCreatorForGoalView(goal: goal, period: period)
            }
            .sheet(isPresented: $showingGeneralPlanCreator) {
                GeneralPlanCreatorView(period: period)
            }
        }
    }
    
    private var completedGoals: Int {
        periodGoals.filter { goal in
            let progress = goalManager.calculateProgress(for: goal)
            return progress.percentage >= 1.0
        }.count
    }
    
    private var totalPoints: Int {
        goalManager.calculateTotalPoints(for: periodGoals)
    }
    
    private var earnedPoints: Int {
        goalManager.calculateTotalProgress(for: periodGoals)
    }
}

// Статистика
struct StatView: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
            
            Text(value)
                .font(.headline)
                .fontWeight(.bold)
                .foregroundColor(.primary)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

// Экран создания плана для конкретной цели
struct PlanCreatorForGoalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    
    let goal: Goal
    let period: PeriodType
    @State private var steps: [PlanStep] = []
    @State private var newStepTitle = ""
    @State private var newStepWeight = 1
    @State private var showingSaveAlert = false
    
    var totalPlanPoints: Int {
        steps.reduce(0) { $0 + $1.weight }
    }
    
    var completedPlanPoints: Int {
        steps.filter { $0.isCompleted }.reduce(0) { $0 + $1.weight }
    }
    
    var progressPercentage: Double {
        guard totalPlanPoints > 0 else { return 0 }
        return Double(completedPlanPoints) / Double(totalPlanPoints)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Основная цель")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(goal.title)
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        if !goal.description.isEmpty {
                            Text(goal.description)
                                .font(.body)
                                .foregroundColor(.secondary)
                        }
                        
                        if !goal.criteria.isEmpty {
                            Text("Критерии: \(goal.criteria)")
                                .font(.caption)
                                .foregroundColor(.orange)
                        }
                    }
                    .padding(.vertical, 4)
                }
                
                Section(header: Text("Прогресс плана")) {
                    if !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Выполнено: \(completedPlanPoints)/\(totalPlanPoints) баллов")
                                    .font(.headline)
                                Spacer()
                                Text("\(Int(progressPercentage * 100))%")
                                    .font(.headline)
                                    .foregroundColor(.blue)
                            }
                            
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .frame(width: geometry.size.width, height: 8)
                                        .foregroundColor(Color(.systemGray4))
                                    
                                    RoundedRectangle(cornerRadius: 4)
                                        .frame(width: progressPercentage * geometry.size.width, height: 8)
                                        .foregroundColor(.blue)
                                        .animation(.easeInOut, value: progressPercentage)
                                }
                            }
                            .frame(height: 8)
                        }
                        .padding(.vertical, 8)
                    } else {
                        Text("Добавьте шаги для отслеживания прогресса")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                
                Section(header: Text("Добавить шаг")) {
                    VStack(spacing: 12) {
                        TextField("Название шага", text: $newStepTitle)
                        Stepper("Вес шага: \(newStepWeight) баллов", value: $newStepWeight, in: 1...10)
                        
                        Button("Добавить шаг") {
                            let newStep = PlanStep(
                                title: newStepTitle,
                                weight: newStepWeight
                            )
                            steps.append(newStep)
                            newStepTitle = ""
                            newStepWeight = 1
                        }
                        .disabled(newStepTitle.isEmpty)
                        .buttonStyle(BorderlessButtonStyle())
                    }
                }
                
                if !steps.isEmpty {
                    Section(header: Text("Шаги плана (\(steps.count))")) {
                        ForEach(steps.indices, id: \.self) { index in
                            PlanStepRow(step: $steps[index])
                        }
                        .onDelete(perform: deleteStep)
                    }
                }
                
                Section {
                    Button("Сохранить план") {
                        savePlan()
                    }
                    .disabled(steps.isEmpty)
                }
            }
            .navigationTitle("План для цели")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                }
                
                if !steps.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        EditButton()
                    }
                }
            }
            .alert("План сохранен", isPresented: $showingSaveAlert) {
                Button("OK") { dismiss() }
            } message: {
                Text("План успешно сохранен и добавлен в цели")
            }
        }
    }
    
    private func deleteStep(at offsets: IndexSet) {
        steps.remove(atOffsets: offsets)
    }
    
    // В PlanCreatorForGoalView замени функцию savePlan на эту:
    private func savePlan() {
        // Создаем цели для каждого шага плана с указанием родительской цели
        for step in steps {
            let newGoal = Goal(
                title: "\(goal.title): \(step.title)",
                description: goal.description,
                weight: step.weight,
                period: period,
                criteria: "Шаг плана для: \(goal.title)",
                parentGoalId: goal.id // Указываем родительскую цель
            )
            goalManager.addGoal(newGoal)
        }
        
        showingSaveAlert = true
    }
}

// Общий план для периода
struct GeneralPlanCreatorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    
    let period: PeriodType
    @State private var planTitle = ""
    @State private var planDescription = ""
    @State private var steps: [PlanStep] = []
    @State private var newStepTitle = ""
    @State private var newStepWeight = 1
    @State private var showingSaveAlert = false
    
    var periodGoals: [Goal] {
        goalManager.goalsForPeriod(period)
    }
    
    var totalPlanPoints: Int {
        steps.reduce(0) { $0 + $1.weight }
    }
    
    var completedPlanPoints: Int {
        steps.filter { $0.isCompleted }.reduce(0) { $0 + $1.weight }
    }
    
    var progressPercentage: Double {
        guard totalPlanPoints > 0 else { return 0 }
        return Double(completedPlanPoints) / Double(totalPlanPoints)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Общий план для \(period.rawValue)")) {
                    TextField("Название плана", text: $planTitle)
                    TextField("Описание плана", text: $planDescription)
                }
                
                Section(header: Text("Прогресс плана")) {
                    if !steps.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Выполнено: \(completedPlanPoints)/\(totalPlanPoints) баллов")
                                    .font(.headline)
                                Spacer()
                                Text("\(Int(progressPercentage * 100))%")
                                    .font(.headline)
                                    .foregroundColor(.blue)
                            }
                            
                            GeometryReader { geometry in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 4)
                                        .frame(width: geometry.size.width, height: 8)
                                        .foregroundColor(Color(.systemGray4))
                                    
                                    RoundedRectangle(cornerRadius: 4)
                                        .frame(width: progressPercentage * geometry.size.width, height: 8)
                                        .foregroundColor(.blue)
                                        .animation(.easeInOut, value: progressPercentage)
                                }
                            }
                            .frame(height: 8)
                        }
                        .padding(.vertical, 8)
                    } else {
                        Text("Добавьте шаги для отслеживания прогресса")
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }
                }
                
                Section(header: Text("Добавить шаг")) {
                    VStack(spacing: 12) {
                        TextField("Название шага", text: $newStepTitle)
                        Stepper("Вес шага: \(newStepWeight) баллов", value: $newStepWeight, in: 1...10)
                        
                        Button("Добавить шаг") {
                            let newStep = PlanStep(
                                title: newStepTitle,
                                weight: newStepWeight
                            )
                            steps.append(newStep)
                            newStepTitle = ""
                            newStepWeight = 1
                        }
                        .disabled(newStepTitle.isEmpty)
                        .buttonStyle(BorderlessButtonStyle())
                    }
                }
                
                if !steps.isEmpty {
                    Section(header: Text("Шаги плана (\(steps.count))")) {
                        ForEach(steps.indices, id: \.self) { index in
                            PlanStepRow(step: $steps[index])
                        }
                        .onDelete(perform: deleteStep)
                    }
                }
                
                Section {
                    Button("Сохранить план") {
                        savePlan()
                    }
                    .disabled(planTitle.isEmpty || steps.isEmpty)
                }
            }
            .navigationTitle("Общий план")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                }
                
                if !steps.isEmpty {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        EditButton()
                    }
                }
            }
            .alert("План сохранен", isPresented: $showingSaveAlert) {
                Button("OK") { dismiss() }
            } message: {
                Text("План успешно сохранен и добавлен в цели")
            }
        }
    }
    
    private func deleteStep(at offsets: IndexSet) {
        steps.remove(atOffsets: offsets)
    }
    
    // В GeneralPlanCreatorView замени функцию savePlan на эту:
    private func savePlan() {
        // Создаем основную цель для плана
        let mainGoal = Goal(
            title: planTitle,
            description: planDescription,
            weight: totalPlanPoints,
            period: period,
            criteria: "Общий план для периода"
        )
        goalManager.addGoal(mainGoal)
        
        // Создаем цели для каждого шага плана с указанием родительской цели
        for step in steps {
            let newGoal = Goal(
                title: "\(planTitle): \(step.title)",
                description: planDescription,
                weight: step.weight,
                period: period,
                criteria: "Шаг общего плана: \(planTitle)",
                parentGoalId: mainGoal.id // Указываем родительскую цель
            )
            goalManager.addGoal(newGoal)
        }
        
        showingSaveAlert = true
    }
}

// Модель шага плана
struct PlanStep: Identifiable {
    let id = UUID()
    var title: String
    var weight: Int
    var isCompleted: Bool = false
}

// Строка шага плана
struct PlanStepRow: View {
    @Binding var step: PlanStep
    
    var body: some View {
        HStack(spacing: 12) {
            Button(action: {
                step.isCompleted.toggle()
            }) {
                Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(step.isCompleted ? .green : .gray)
                    .font(.title3)
            }
            .buttonStyle(BorderlessButtonStyle())
            
            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(.body)
                    .foregroundColor(step.isCompleted ? .gray : .primary)
                    .strikethrough(step.isCompleted)
                
                Text("\(step.weight) баллов")
                    .font(.caption)
                    .foregroundColor(.blue)
            }
            
            Spacer()
        }
        .padding(.vertical, 8)
    }
}

// Строка цели в таблице
struct GoalRowView: View {
    let goal: Goal
    let onEdit: (Goal) -> Void
    @EnvironmentObject var goalManager: GoalManager
    
    var body: some View {
        HStack(spacing: 16) {
            // Чекбокс выполнения - ОТДЕЛЬНАЯ КНОПКА
            Button(action: { 
                toggleCompletion()
            }) {
                ZStack {
                    Circle()
                        .fill(goal.isCompleted ? Color.green : Color.clear)
                        .frame(width: 28, height: 28)
                    
                    Circle()
                        .stroke(goal.isCompleted ? Color.green : Color.gray, lineWidth: 2)
                        .frame(width: 28, height: 28)
                    
                    if goal.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
            }
            .buttonStyle(BorderlessButtonStyle())
            
            // Основной контент
            VStack(alignment: .leading, spacing: 6) {
                Text(goal.title)
                    .font(.headline)
                    .strikethrough(goal.isCompleted)
                    .foregroundColor(goal.isCompleted ? .gray : .primary)
                    .lineLimit(2)
                
                if !goal.criteria.isEmpty {
                    Text("Критерии: \(goal.criteria)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            
            Spacer()
            
            Text("\(goal.weight)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .frame(width: 32, height: 32)
                .background(
                    Circle()
                        .fill(goal.isCompleted ? Color.green : Color.blue)
                )
            
            // Кнопка редактирования - ОТДЕЛЬНАЯ КНОПКА
            Button(action: { 
                onEdit(goal)
            }) {
                Image(systemName: "pencil.circle.fill")
                    .font(.title3)
                    .foregroundColor(.blue.opacity(0.7))
            }
            .buttonStyle(BorderlessButtonStyle())
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
    }
    
    private func toggleCompletion() {
        var updatedGoal = goal
        updatedGoal.isCompleted.toggle()
        goalManager.updateGoal(updatedGoal)
    }
}

// Экран добавления цели
struct AddGoalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    
    let period: PeriodType
    let selectedDate: Date?
    @State private var title = ""
    @State private var criteria = ""
    @State private var weight = 1
    @State private var description = ""
    @State private var selectedYearlyGoal: Goal?
    @State private var timeSpent: Double = 0.0
    
    init(period: PeriodType, selectedDate: Date? = nil) {
        self.period = period
        self.selectedDate = selectedDate
    }
    
    var yearlyGoals: [Goal] {
        goalManager.getYearlyGoals()
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Основная информация")) {
                    TextField("Название задачи", text: $title)
                    TextField("Критерии выполнения", text: $criteria)
                    Stepper("Вес: \(weight) балл(ов)", value: $weight, in: 1...10)
                }
                
                Section(header: Text("Описание")) {
                    TextEditor(text: $description)
                        .frame(height: 100)
                }
                
                // Привязка к годовой цели (только для дневных задач)
                if period == .day && !yearlyGoals.isEmpty {
                    Section(header: Text("Привязка к годовой цели")) {
                        Picker("Годовая цель", selection: $selectedYearlyGoal) {
                            Text("Не выбрано").tag(nil as Goal?)
                            ForEach(yearlyGoals) { goal in
                                Text(goal.title).tag(goal as Goal?)
                            }
                        }
                        .pickerStyle(MenuPickerStyle())
                        
                        if let selectedGoal = selectedYearlyGoal {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(selectedGoal.title)
                                    .font(.subheadline)
                                    .foregroundColor(.primary)
                                if !selectedGoal.description.isEmpty {
                                    Text(selectedGoal.description)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                
                // Время выполнения (только для дневных задач)
                if period == .day {
                    Section(header: Text("Время выполнения")) {
                        VStack(spacing: 12) {
                            HStack {
                                Text("Затраченное время:")
                                Spacer()
                                Text("\(timeSpent, specifier: "%.1f") ч")
                                    .fontWeight(.semibold)
                                    .foregroundColor(.blue)
                            }
                            
                            Slider(value: $timeSpent, in: 0...24, step: 0.5) {
                                Text("Время")
                            } minimumValueLabel: {
                                Text("0ч")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } maximumValueLabel: {
                                Text("24ч")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            HStack {
                                ForEach([0, 0.5, 1, 2, 4], id: \.self) { hours in
                                    Button("\(hours, specifier: "%.1f")") {
                                        withAnimation {
                                            timeSpent = hours
                                        }
                                    }
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(timeSpent == hours ? Color.blue : Color.gray.opacity(0.2))
                                    .foregroundColor(timeSpent == hours ? .white : .primary)
                                    .cornerRadius(6)
                                }
                            }
                        }
                    }
                }
                
                Section {
                    Button("Сохранить") {
                        saveGoal()
                    }
                    .disabled(title.isEmpty)
                }
            }
            .navigationTitle("Новая задача")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
    }
    
    private func saveGoal() {
        var newGoal = Goal(
            title: title,
            description: description,
            weight: weight,
            period: period,
            criteria: criteria,
            yearlyGoalId: selectedYearlyGoal?.id,
            timeSpent: timeSpent > 0 ? timeSpent : nil
        )
        
        // Если указана дата, устанавливаем ее
        if let selectedDate = selectedDate {
            var updatedGoal = newGoal
            updatedGoal.createdAt = selectedDate
            goalManager.addGoal(updatedGoal)
        } else {
            goalManager.addGoal(newGoal)
        }
        
        dismiss()
    }
}

// Экран редактирования цели
struct EditGoalView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var goalManager: GoalManager
    
    let goal: Goal
    @State private var title: String
    @State private var criteria: String
    @State private var weight: Int
    @State private var description: String
    @State private var selectedYearlyGoal: Goal?
    @State private var timeSpent: Double
    @State private var isCompleted: Bool
    
    init(goal: Goal) {
        self.goal = goal
        _title = State(initialValue: goal.title)
        _criteria = State(initialValue: goal.criteria)
        _weight = State(initialValue: goal.weight)
        _description = State(initialValue: goal.description)
        _selectedYearlyGoal = State(initialValue: nil)
        _timeSpent = State(initialValue: goal.timeSpent ?? 0.0)
        _isCompleted = State(initialValue: goal.isCompleted)
    }
    
    var yearlyGoals: [Goal] {
        goalManager.getYearlyGoals()
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Основная информация")) {
                    TextField("Название задачи", text: $title)
                    TextField("Критерии выполнения", text: $criteria)
                    Stepper("Вес: \(weight) балл(ов)", value: $weight, in: 1...10)
                    
                    Toggle("Выполнено", isOn: $isCompleted)
                }
                
                Section(header: Text("Описание")) {
                    TextEditor(text: $description)
                        .frame(height: 100)
                }
                
                // Привязка к годовой цели (только для дневных задач)
                if goal.period == .day && !yearlyGoals.isEmpty {
                    Section(header: Text("Привязка к годовой цели")) {
                        Picker("Годовая цель", selection: $selectedYearlyGoal) {
                            Text("Не выбрано").tag(nil as Goal?)
                            ForEach(yearlyGoals) { yearlyGoal in
                                Text(yearlyGoal.title).tag(yearlyGoal as Goal?)
                            }
                        }
                        .pickerStyle(MenuPickerStyle())
                    }
                }
                
                // Время выполнения (только для дневных задач)
                if goal.period == .day {
                    Section(header: Text("Время выполнения")) {
                        VStack(spacing: 12) {
                            HStack {
                                Text("Затраченное время:")
                                Spacer()
                                Text("\(timeSpent, specifier: "%.1f") ч")
                                    .fontWeight(.semibold)
                                    .foregroundColor(.blue)
                            }
                            
                            Slider(value: $timeSpent, in: 0...24, step: 0.5) {
                                Text("Время")
                            } minimumValueLabel: {
                                Text("0ч")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            } maximumValueLabel: {
                                Text("24ч")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            
                            HStack {
                                ForEach([0, 0.5, 1, 2, 4], id: \.self) { hours in
                                    Button("\(hours, specifier: "%.1f")") {
                                        withAnimation {
                                            timeSpent = hours
                                        }
                                    }
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(timeSpent == hours ? Color.blue : Color.gray.opacity(0.2))
                                    .foregroundColor(timeSpent == hours ? .white : .primary)
                                    .cornerRadius(6)
                                }
                            }
                        }
                    }
                }
                
                Section {
                    Button("Сохранить изменения") {
                        updateGoal()
                    }
                    .disabled(title.isEmpty)
                    
                    Button("Удалить задачу", role: .destructive) {
                        deleteGoal()
                    }
                }
            }
            .navigationTitle("Редактирование")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                }
            }
            .onAppear {
                // Загружаем привязанную годовую цель
                if let yearlyGoalId = goal.yearlyGoalId,
                   let yearlyGoal = yearlyGoals.first(where: { $0.id == yearlyGoalId }) {
                    selectedYearlyGoal = yearlyGoal
                }
            }
        }
    }
    
    private func updateGoal() {
        var updatedGoal = goal
        updatedGoal.title = title
        updatedGoal.criteria = criteria
        updatedGoal.weight = weight
        updatedGoal.description = description
        updatedGoal.isCompleted = isCompleted
        updatedGoal.yearlyGoalId = selectedYearlyGoal?.id
        updatedGoal.timeSpent = timeSpent > 0 ? timeSpent : nil
        
        if isCompleted && goal.completedAt == nil {
            updatedGoal.completedAt = Date()
        } else if !isCompleted {
            updatedGoal.completedAt = nil
        }
        
        goalManager.updateGoal(updatedGoal)
        dismiss()
    }
    
    private func deleteGoal() {
        goalManager.deleteGoal(goal)
        dismiss()
    }
}

// Вкладка отчетов
struct ReportsTabView: View {
    @EnvironmentObject var goalManager: GoalManager
    @State private var selectedPeriod: ReportPeriod = .month
    @State private var selectedStatType: StatType = .completionRate
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Заголовок и фильтры
                VStack(spacing: 16) {
                    Text("Отчеты")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    // Фильтр периода
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Период")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        Picker("Период", selection: $selectedPeriod) {
                            ForEach(ReportPeriod.allCases, id: \.self) { period in
                                Text(period.rawValue).tag(period)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                    
                    // Фильтр типа статистики
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Тип статистики")
                            .font(.headline)
                            .foregroundColor(.primary)
                        
                        Picker("Тип статистики", selection: $selectedStatType) {
                            ForEach(StatType.allCases, id: \.self) { type in
                                Text(type.rawValue).tag(type)
                            }
                        }
                        .pickerStyle(SegmentedPickerStyle())
                    }
                }
                .padding()
                
                // Основная статистика
                ScrollView {
                    VStack(spacing: 20) {
                        // Статистика дней
                        DaysStatsView(period: selectedPeriod)
                        
                        // График прогресса
                        ProgressChartView(period: selectedPeriod, statType: selectedStatType)
                        
                        // Детальная статистика
                        DetailedStatsView(period: selectedPeriod)
                    }
                    .padding()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// Перечисление для периодов отчетов
enum ReportPeriod: String, CaseIterable {
    case week = "Неделя"
    case month = "Месяц"
    case threeMonths = "3 месяца"
    case year = "Год"
    
    var dateRange: (start: Date, end: Date) {
        let calendar = Calendar.current
        let now = Date()
        
        switch self {
        case .week:
            let start = calendar.date(byAdding: .day, value: -6, to: now)!
            return (start, now)
        case .month:
            let start = calendar.date(byAdding: .month, value: -1, to: now)!
            return (start, now)
        case .threeMonths:
            let start = calendar.date(byAdding: .month, value: -3, to: now)!
            return (start, now)
        case .year:
            let start = calendar.date(byAdding: .year, value: -1, to: now)!
            return (start, now)
        }
    }
}

// Перечисление для типа статистики
enum StatType: String, CaseIterable {
    case completionRate = "Выполнение"
    case points = "Баллы"
    case streak = "Серия"
}

// Статистика дней
struct DaysStatsView: View {
    @EnvironmentObject var goalManager: GoalManager
    let period: ReportPeriod
    
    var dayStats: (total: Int, won: Int, lost: Int, completionRate: Double) {
        calculateDayStats()
    }
    
    var currentStreak: Int {
        calculateCurrentStreak()
    }
    
    var body: some View {
        VStack(spacing: 16) {
            Text("Статистика дней")
                .font(.title2)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            HStack(spacing: 12) {
                // Выигранные дни
                StatCard(
                    title: "Выиграно",
                    value: "\(dayStats.won)",
                    subtitle: "дней",
                    color: .green,
                    icon: "checkmark.circle.fill"
                )
                
                // Проигранные дни
                StatCard(
                    title: "Проиграно",
                    value: "\(dayStats.lost)",
                    subtitle: "дней",
                    color: .red,
                    icon: "xmark.circle.fill"
                )
            }
            
            HStack(spacing: 12) {
                // Процент выполнения
                StatCard(
                    title: "Выполнение",
                    value: "\(Int(dayStats.completionRate * 100))%",
                    subtitle: "успешных дней",
                    color: .blue,
                    icon: "chart.pie.fill"
                )
                
                // Текущая серия
                StatCard(
                    title: "Серия",
                    value: "\(currentStreak)",
                    subtitle: "дней подряд",
                    color: .orange,
                    icon: "flame.fill"
                )
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
    
    private func calculateDayStats() -> (total: Int, won: Int, lost: Int, completionRate: Double) {
        let calendar = Calendar.current
        let range = period.dateRange
        var currentDate = range.start
        var totalDays = 0
        var wonDays = 0
        var lostDays = 0
        
        while currentDate <= range.end {
            let dayGoals = goalManager.goals.filter { goal in
                calendar.isDate(goal.createdAt, inSameDayAs: currentDate) && 
                goal.period == .day && 
                goal.parentGoalId == nil
            }
            
            if !dayGoals.isEmpty {
                totalDays += 1
                let totalPoints = goalManager.calculateTotalPoints(for: dayGoals)
                let progress = goalManager.calculateTotalProgress(for: dayGoals)
                let targetPoints = Int(Double(totalPoints) * Double(goalManager.dailyPointsTarget) / 100.0)
                
                if progress >= targetPoints {
                    wonDays += 1
                } else {
                    lostDays += 1
                }
            }
            
            currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        }
        
        let completionRate = totalDays > 0 ? Double(wonDays) / Double(totalDays) : 0.0
        return (totalDays, wonDays, lostDays, completionRate)
    }
    
    private func calculateCurrentStreak() -> Int {
        let calendar = Calendar.current
        var currentDate = Date()
        var streak = 0
        
        while true {
            let dayGoals = goalManager.goals.filter { goal in
                calendar.isDate(goal.createdAt, inSameDayAs: currentDate) && 
                goal.period == .day && 
                goal.parentGoalId == nil
            }
            
            guard !dayGoals.isEmpty else { break }
            
            let totalPoints = goalManager.calculateTotalPoints(for: dayGoals)
            let progress = goalManager.calculateTotalProgress(for: dayGoals)
            let targetPoints = Int(Double(totalPoints) * Double(goalManager.dailyPointsTarget) / 100.0)
            
            if progress >= targetPoints {
                streak += 1
                currentDate = calendar.date(byAdding: .day, value: -1, to: currentDate)!
            } else {
                break
            }
        }
        
        return streak
    }
}

// График прогресса
struct ProgressChartView: View {
    @EnvironmentObject var goalManager: GoalManager
    let period: ReportPeriod
    let statType: StatType
    
    var body: some View {
        VStack(spacing: 16) {
            Text("График прогресса")
                .font(.title2)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            ChartContainerView(period: period, statType: statType)
                .frame(height: 200)
                .padding(.vertical, 8)
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
}

// Контейнер для графика
struct ChartContainerView: View {
    @EnvironmentObject var goalManager: GoalManager
    let period: ReportPeriod
    let statType: StatType
    
    var chartData: [ChartDataPoint] {
        generateChartData()
    }
    
    var body: some View {
        ZStack {
            // Фон
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(.systemGray6))
            
            if chartData.isEmpty {
                Text("Нет данных за выбранный период")
                    .foregroundColor(.secondary)
                    .font(.body)
            } else {
                LineChartView(data: chartData, statType: statType)
            }
        }
    }
    
    private func generateChartData() -> [ChartDataPoint] {
        let calendar = Calendar.current
        let range = period.dateRange
        var currentDate = range.start
        var data: [ChartDataPoint] = []
        var cumulativeValue = 0.0
        
        while currentDate <= range.end {
            let dayGoals = goalManager.goals.filter { goal in
                calendar.isDate(goal.createdAt, inSameDayAs: currentDate) && 
                goal.period == .day && 
                goal.parentGoalId == nil
            }
            
            if !dayGoals.isEmpty {
                let totalPoints = goalManager.calculateTotalPoints(for: dayGoals)
                let progress = goalManager.calculateTotalProgress(for: dayGoals)
                let targetPoints = Int(Double(totalPoints) * Double(goalManager.dailyPointsTarget) / 100.0)
                
                let dayValue: Double
                switch statType {
                case .completionRate:
                    dayValue = totalPoints > 0 ? Double(progress) / Double(totalPoints) : 0.0
                case .points:
                    dayValue = Double(progress)
                case .streak:
                    // Для серии: +1 если день выигран, -1 если проигран, 0 если нет данных
                    if progress >= targetPoints {
                        dayValue = 1.0
                    } else {
                        dayValue = -1.0
                    }
                }
                
                cumulativeValue += dayValue
                
                let dataPoint = ChartDataPoint(
                    date: currentDate,
                    value: cumulativeValue,
                    isPositive: dayValue >= 0,
                    dayProgress: totalPoints > 0 ? Double(progress) / Double(totalPoints) : 0.0,
                    points: progress
                )
                data.append(dataPoint)
            }
            
            currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        }
        
        return data
    }
}

// Модель для точек графика
struct ChartDataPoint {
    let date: Date
    let value: Double
    let isPositive: Bool
    let dayProgress: Double
    let points: Int
}

// Вью для линейного графика
struct LineChartView: View {
    let data: [ChartDataPoint]
    let statType: StatType
    
    private var minValue: Double {
        data.map { $0.value }.min() ?? 0
    }
    
    private var maxValue: Double {
        data.map { $0.value }.max() ?? 1
    }
    
    private var valueRange: Double {
        maxValue - minValue
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Линия графика
                Path { path in
                    guard let firstPoint = data.first else { return }
                    
                    let xStep = geometry.size.width / CGFloat(data.count - 1)
                    let yScale = geometry.size.height / CGFloat(valueRange == 0 ? 1 : valueRange)
                    
                    let firstX: CGFloat = 0
                    let firstY = geometry.size.height - CGFloat((firstPoint.value - minValue) * yScale)
                    path.move(to: CGPoint(x: firstX, y: firstY))
                    
                    for (index, point) in data.enumerated().dropFirst() {
                        let x = CGFloat(index) * xStep
                        let y = geometry.size.height - CGFloat((point.value - minValue) * yScale)
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                .stroke(
                    LinearGradient(
                        colors: [.blue, .purple],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
                
                // Точки на графике
                ForEach(Array(data.enumerated()), id: \.offset) { index, point in
                    let xStep = geometry.size.width / CGFloat(data.count - 1)
                    let x = CGFloat(index) * xStep
                    let y = geometry.size.height - CGFloat((point.value - minValue) * (geometry.size.height / (valueRange == 0 ? 1 : valueRange)))
                    
                    Circle()
                        .fill(point.isPositive ? Color.green : Color.red)
                        .frame(width: 8, height: 8)
                        .position(x: x, y: y)
                }
            }
        }
    }
}

// Детальная статистика
struct DetailedStatsView: View {
    @EnvironmentObject var goalManager: GoalManager
    let period: ReportPeriod
    
    var body: some View {
        VStack(spacing: 16) {
            Text("Детальная статистика")
                .font(.title2)
                .fontWeight(.bold)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            let stats = calculateDetailedStats()
            
            VStack(spacing: 12) {
                StatRow(title: "Всего задач", value: "\(stats.totalGoals)")
                StatRow(title: "Выполнено задач", value: "\(stats.completedGoals)")
                StatRow(title: "Общее время", value: "\(stats.totalDays) дней")
                StatRow(title: "Средний прогресс", value: "\(Int(stats.averageProgress * 100))%")
                StatRow(title: "Лучший день", value: "\(stats.bestDayPoints) баллов")
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.1), radius: 5, x: 0, y: 2)
    }
    
    private func calculateDetailedStats() -> (totalGoals: Int, completedGoals: Int, totalDays: Int, averageProgress: Double, bestDayPoints: Int) {
        let calendar = Calendar.current
        let range = period.dateRange
        var currentDate = range.start
        var totalGoals = 0
        var completedGoals = 0
        var daysWithData = 0
        var totalProgress = 0.0
        var bestDayPoints = 0
        
        while currentDate <= range.end {
            let dayGoals = goalManager.goals.filter { goal in
                calendar.isDate(goal.createdAt, inSameDayAs: currentDate) && 
                goal.period == .day && 
                goal.parentGoalId == nil
            }
            
            if !dayGoals.isEmpty {
                daysWithData += 1
                let dayPoints = goalManager.calculateTotalProgress(for: dayGoals)
                let dayTotalPoints = goalManager.calculateTotalPoints(for: dayGoals)
                
                totalGoals += dayGoals.count
                completedGoals += dayGoals.filter { $0.isCompleted }.count
                
                if dayTotalPoints > 0 {
                    totalProgress += Double(dayPoints) / Double(dayTotalPoints)
                }
                
                if dayPoints > bestDayPoints {
                    bestDayPoints = dayPoints
                }
            }
            
            currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        }
        
        let averageProgress = daysWithData > 0 ? totalProgress / Double(daysWithData) : 0.0
        
        return (totalGoals, completedGoals, daysWithData, averageProgress, bestDayPoints)
    }
}

// Компонент для строки статистики
struct StatRow: View {
    let title: String
    let value: String
    
    var body: some View {
        HStack {
            Text(title)
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundColor(.blue)
        }
        .font(.body)
    }
}

// Компонент для карточки статистики
struct StatCard: View {
    let title: String
    let value: String
    let subtitle: String
    let color: Color
    let icon: String
    
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundColor(.primary)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            
            Text(subtitle)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

// Экран статистики по годовым целям
struct YearlyGoalsStatsView: View {
    @EnvironmentObject var goalManager: GoalManager
    
    var body: some View {
        NavigationView {
            List {
                ForEach(goalManager.getYearlyGoals()) { yearlyGoal in
                    YearlyGoalStatsRow(yearlyGoal: yearlyGoal)
                }
            }
            .navigationTitle("Прогресс по годовым целям")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// Строка статистики годовой цели
struct YearlyGoalStatsRow: View {
    @EnvironmentObject var goalManager: GoalManager
    let yearlyGoal: Goal
    
    var progress: (completed: Int, total: Int, percentage: Double, totalTime: Double) {
        goalManager.getYearlyGoalProgress(yearlyGoal)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(yearlyGoal.title)
                .font(.headline)
                .foregroundColor(.primary)
            
            if !yearlyGoal.description.isEmpty {
                Text(yearlyGoal.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            
            // Прогресс
            VStack(spacing: 8) {
                HStack {
                    Text("Прогресс: \(progress.completed)/\(progress.total) баллов")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int(progress.percentage * 100))%")
                        .font(.headline)
                        .foregroundColor(.blue)
                }
                
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .frame(width: geometry.size.width, height: 8)
                            .foregroundColor(Color(.systemGray4))
                        
                        RoundedRectangle(cornerRadius: 4)
                            .frame(width: progress.percentage * geometry.size.width, height: 8)
                            .foregroundColor(.blue)
                    }
                }
                .frame(height: 8)
            }
            
            // Затраченное время
            if progress.totalTime > 0 {
                HStack {
                    Image(systemName: "clock")
                        .foregroundColor(.orange)
                    Text("Затрачено времени: \(progress.totalTime, specifier: "%.1f") ч")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }
        }
        .padding(.vertical, 8)
    }
}

// Вкладка материалов (заглушка)
struct MaterialsTabView: View {
    var body: some View {
        NavigationView {
            VStack {
                Text("Полезные материалы")
                    .font(.title)
                Text("Статьи, видео, книги по продуктивности")
                    .foregroundColor(.gray)
            }
            .navigationTitle("Материалы")
        }
    }
}

// Заглушка для добавления кастомного периода
struct AddCustomPeriodView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack {
                Text("Добавление кастомного периода")
                    .font(.title2)
                    .padding()
                
                Text("Эта функция в разработке")
                    .foregroundColor(.secondary)
                
                Spacer()
                
                Button("Закрыть") {
                    dismiss()
                }
                .padding()
            }
            .navigationTitle("Новый период")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
    }
}

// Extension для поддержки Binding с Optional PeriodType
extension PeriodType: Identifiable {
    public var id: String { self.rawValue }
}

// Предварительный просмотр
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
