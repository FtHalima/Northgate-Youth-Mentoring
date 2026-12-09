public with sharing class YouthSummaryController {
    private static final String MENTORING = 'One-to-One Mentoring';
    private static final String STUDY = 'Saturday Study Hall';

    @AuraEnabled(cacheable=true)
    public static Map<String, Object> loadSummary(Id recordId) {
        List<Account> youth = [
            SELECT Name, PersonContactId FROM Account
            WHERE Id = :recordId AND IsPersonAccount = true
            AND Participant_Roles__c INCLUDES ('Youth') WITH USER_MODE
        ];
        if (youth.isEmpty()) return null;
        Id person = youth[0].PersonContactId;
        Date today = Date.today();
        Date saturday = today.addDays(-1 - Math.mod(Date.newInstance(2000,1,1).daysBetween(today) + 6, 7));
        Date january = Date.newInstance(today.year(), 1, 9);
        Date september = Date.newInstance(today.year(), 9, 1);
        Date term = today < january ? september.addYears(-1) : (today < september ? january : september);
        Set<String> programs = new Set<String>{MENTORING, STUDY};
        List<ProgramEnrollment> enrollments = [
            SELECT Id, Program.Name, Status, StartDate FROM ProgramEnrollment
            WHERE (AccountId = :recordId OR ContactId = :person) AND Program.Name IN :programs
            WITH USER_MODE ORDER BY StartDate DESC NULLS LAST
        ];
        Set<Id> mentoringIds = new Set<Id>();
        Set<Id> studyIds = new Set<Id>();
        for (ProgramEnrollment entry : enrollments) {
            if (entry.Program.Name == MENTORING) mentoringIds.add(entry.Id);
            else studyIds.add(entry.Id);
        }
        Set<String> homes = new Set<String>();
        for (AccountContactRelation link : [
            SELECT Account.Name FROM AccountContactRelation
            WHERE ContactId = :person
            AND IsActive = true
            AND IsDirect = false
            AND Roles INCLUDES ('Child')
            WITH USER_MODE
        ]) {
            homes.add(link.Account.Name);
        }
        Map<Id, String> guardians = new Map<Id, String>();
        Map<Id, String> mentors = new Map<Id, String>();
        for (ContactContactRelation link : [
            SELECT ContactId, Contact.Name, Contact.Phone, RelatedContactId,
                   RelatedContact.Name, RelatedContact.Phone, PartyRoleRelation.RoleName,
                   PartyRoleRelation.RelatedRoleName
            FROM ContactContactRelation WHERE (RelatedContactId = :person OR ContactId = :person)
            AND IsActive = true AND (StartDate = null OR StartDate <= :today)
            AND (EndDate = null OR EndDate >= :today) WITH USER_MODE
        ]) {
            Boolean incoming = link.RelatedContactId == person;
            Contact other = incoming ? link.Contact : link.RelatedContact;
            String role = incoming ? link.PartyRoleRelation.RoleName : link.PartyRoleRelation.RelatedRoleName;
            if (role == 'Mentor') mentors.put(other.Id, other.Name);
            if (role == 'Guardian') guardians.put(other.Id, other.Name +
                (String.isBlank(other.Phone) ? '' : ' · ' + other.Phone));
        }
        Datetime until = Datetime.newInstanceGmt(today.addDays(1), Time.newInstance(0,0,0,0));
        Datetime since = Datetime.newInstanceGmt(term, Time.newInstance(0,0,0,0));
        List<Date> meetings = new List<Date>();
        for (BenefitDisbursement visit : [
            SELECT ActualCompletionDate FROM BenefitDisbursement
            WHERE ProgramEnrollmentId IN :mentoringIds AND DisbursementStatus = 'Completed'
            AND ActualCompletionDate < :until AND BenefitAssignment.Benefit.Name = 'Mentoring Meeting'
            WITH USER_MODE ORDER BY ActualCompletionDate DESC LIMIT 3
        ]) meetings.add(visit.ActualCompletionDate.dateGmt());
        Set<Date> visits = new Set<Date>();
        for (BenefitDisbursement visit : [
            SELECT ActualCompletionDate FROM BenefitDisbursement
            WHERE ProgramEnrollmentId IN :studyIds AND DisbursementStatus = 'Completed'
            AND ActualCompletionDate >= :since AND ActualCompletionDate < :until
            AND BenefitAssignment.Benefit.Name = 'Study Hall Attendance' WITH USER_MODE
        ]) visits.add(visit.ActualCompletionDate.dateGmt());
        return new Map<String,Object>{
            'name' => youth[0].Name, 'households' => homes, 'guardians' => guardians.values(),
            'mentors' => mentors.values(), 'enrollments' => enrollments, 'meetings' => meetings,
            'overdue' => !mentors.isEmpty() && !meetings.isEmpty() && meetings[0].daysBetween(today) >= 21,
            'term' => term, 'count' => visits.size(), 'saturday' => saturday,
            'attended' => visits.contains(saturday), 'beforeTerm' => saturday < term
        };
    }
}
