import { LightningElement, api, wire } from 'lwc';
import loadSummary from '@salesforce/apex/YouthSummaryController.loadSummary';

const dateFormat = new Intl.DateTimeFormat('en-US', {
    month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC'
});
function dateLabel(value) {
    return value ? dateFormat.format(new Date(value)) : '';
}

export default class YouthSummary extends LightningElement {
    @api recordId;
    summary;
    failed = false;

    @wire(loadSummary, { recordId: '$recordId' })
    readSummary({ data, error }) {
        this.failed = Boolean(error);
        this.summary = undefined;
        if (!data) return;

        const enrollments = ['One-to-One Mentoring', 'Saturday Study Hall'].map(name => {
            const row = data.enrollments.find(item => item.Program.Name === name);
            return {
                name,
                status: row?.Status || 'No enrollment recorded',
                start: dateLabel(row?.StartDate)
            };
        });
        const mentoring = enrollments[0];
        let mentor = data.mentors.join(', ') || 'No active mentor recorded';
        if (!data.mentors.length && mentoring.status === 'Waitlisted') {
            mentor = 'Waiting for a mentor';
            if (mentoring.start) mentor += ' since ' + mentoring.start;
        }
        this.summary = {
            ...data, enrollments, mentor,
            household: data.households.join(', ') || 'No household recorded',
            guardians: data.guardians.join(' • ') || 'No active guardian link recorded',
            latest: dateLabel(data.meetings[0]) || 'No meetings recorded',
            previous: data.meetings.slice(1).map(dateLabel).join(' · '),
            termStart: dateLabel(data.term),
            lastSaturday: dateLabel(data.saturday),
            attendance: data.beforeTerm ? 'Outside this term' :
                (data.attended ? 'Present' : 'No attendance recorded'),
            unit: data.count === 1 ? 'visit' : 'visits'
        };
    }
}
