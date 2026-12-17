# List of Tamanu reports

## Standard

### Admissions line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients with a hospital admission started within the selected date range. The report includes both active and discharged admissions. Patients are listed in order of most recent admission by admission date and time. The discharge date is displayed if the patient has been discharged, 
otherwise if the encounter is active this column will appear blank. 

The below information is included for each hospital admission:
- List of all assigned departments and the date and time a patient was assigned to each department.
- List of all assigned areas and the date and time a patient was assigned to each area.
- List of all assigned locations and the date and time a patient was assigned to each location.
- List of all primary and secondary diagnoses (including code) with a certainty of 'Confirmed', 'Suspected', or 'Emergency'. Diagnoses with a certainty of 'Disproven' or 'Recorded in error' are excluded. 


**Filters**

Facility, Patient billing type, Admitting clinician, Area, Department, Admission status

**Default date range**: 7days


---

### Audit discharge line list *(sensitive version available)*

**Report Description**

This report lists patients whose discharge was recorded in Tamanu within the selected date range.

The date range filters on when the discharge was recorded, that is when a user completed the discharge form, and NOT on the discharge date and time entered on that form. Both are shown side by side, along with the number of days between them, so that a backlog of discharges recorded late can be monitored.

The below information is included for each discharge:
- Discharge date and time as entered on the discharge form.
- Discharge recorded date and time, being when the discharge was actually recorded in Tamanu.
- Days between discharge and recording. Zero means the discharge was recorded on the day it happened.
- Discharging clinician named on the form, and the user who completed the form. These are often different people.
- Whether the discharge was automatic. Tamanu discharges some encounters automatically, for example outpatient encounters left open overnight, and encounters closed on registering a patient death. Use the discharge type filter to include or exclude these.
- Number of times the discharge was edited after it was first recorded.
- Primary and secondary diagnoses recorded against the encounter, with their diagnosis codes in separate columns.

Discharges recorded before change logging was enabled on this deployment show no recorded date and time, no days between discharge and recording, and no recording user or edit count.

**Filters**

Facility, Department, Encounter type, Discharge type

**Default date range**: 30days


---

### Audit encounter invoice *(sensitive version available)*

**Report Description**

Audit report for reviewing invoices against encounters. The date range filters on encounter start date, so each row represents an encounter that started within the range. Use the 'Include in-progress encounters' filter (defaults to Yes) to include non-discharged encounters; included rows appear with an empty encounter end date. Test patients are excluded.

Columns included:
- Patient identification (ID, name, date of birth, age, sex, billing type).
- Encounter start and end dates and times with length of stay.
- Facility and discharging department.
- Supervising clinician.
- Invoice finalised date and time.
- Invoice total - sum of price x quantity for all items on non-cancelled invoices.
- Insurance coverage - calculated from insurance plan coverage percentages applied to insurable items on non-cancelled invoices. Uses finalised coverage values where available and falls back to current plan values for in-progress invoices.
- Patient subtotal - invoice total minus insurance coverage minus invoice-level discount.
- Patient payment - net patient payments (payments minus refunds) against non-cancelled invoices.
- Patient total - patient subtotal minus patient payment (outstanding balance).
- Invoice products with no category - items on non-cancelled invoices that have no product category assigned, which typically indicates manually added fees (e.g. encounter fees added outside the product catalogue) or products with a broken category reference.

**Filters**

Facility, Department, Patient billing type, Supervising clinician, Include in-progress encounters (default Yes)

**Default date range**: 7days


---

### Audit outpatient appointments *(sensitive version available)*

**Report Description**

This report shows an audit log of all modifications and cancellations to outpatient appointments. Each row represents a change event, showing both the current appointment details and the previous values before the change. The report is designed to track which Tamanu users are creating and editing appointments. Status-only changes (e.g., Confirmed to Arrived) are excluded unless the status change is to Cancelled. If an appointment is changed multiple times, each modification will appear as a separate line. The date range filters when a change was recorded, not when the appointment is scheduled.

**Filters**

Facility

**Default date range**: 24hours


---

### Audit patient details edit

**Report Description**

This report lists all of the users that have edited the selected patient's personal details for the selected date range and parameters. Specifically the report tracks edits to the patient 'Details' component where personally identifiable information is recorded such as name, date of birth, contact information and insurance details.
Edits are listed in chronological order. If multiple changes are made to an individual patient's details within a minute, these changes will be grouped together and displayed as a single edit in the report.

**Filters**

Patient, User

**Default date range**: 24hours


---

### Audit patient views

**Report Description**

This report lists all of the users that have viewed the selected patient's record for the selected date range and parameters. A patient 'view' is defined as a single access to a patient record where a patient record can be accessed from a patient listing table such as the 'All patients' table, the 'Active lab requests' table, or the 'Immunisation register'. A patient record can also be accessed via features such as the 'Recently viewed patients' and the scheduling module. 
Views are listed in chronological order. If multiple views are made to a patient's record within a logged session, these views will be grouped together and displayed as a single view in the report.

**Filters**

Patient, User

**Default date range**: 24hours


---

### Deceased patients line list

**Report Description**

This report generates a list of all deceased patients within the selected parameters. Patients are listed in chronological order by date and time of death. 
The report includes all details documented in the patient death record. 

**Filters**

Facility, Cause of death, Due to (or as a consequence of), Other contributing condition, Manner of death

**Default date range**: allTime


---

### Emergency triage line list *(sensitive version available)*

**Report Description**

This report generates a list of emergency department presentations triaged within the selected date range, one row per triage record, in order of triage time.

For each presentation the report includes the triage category and arrival mode, the chief and secondary complaint, any diagnoses and medications recorded during the encounter, and the times of triage and of the start of active care.

'Waiting time triage to active care' is the interval between triage and the time the triage record was closed, shown as total hours, minutes and seconds (hh:mm:ss). A stay longer than a day appears as, for example, 29:28:00.

'Target time met' compares that waiting time against the target for the patient's triage category. Targets default to Australasian Triage Scale intervals, with a 2-minute allowance for Category 1 rather than literal 'immediate' (Category 2 within 10 minutes, Category 3 within 30, Category 4 within 60, Category 5 within 120), and are configured per deployment. The column is blank while a patient is still waiting.

'Discharged from ED or admitted' shows 'Admitted' where the encounter went on to an inpatient admission, and 'Discharged' where the encounter has ended. It is blank while the encounter is still open. A death in the department is not reported as a separate outcome -- the discharge disposition column carries it.

'Total length of stay' runs from triage to the end of the encounter, so for an admitted patient it spans the whole inpatient episode.

**Filters**

Facility, Triage category

**Default date range**: 30days


---

### Encounter diets line list *(sensitive version available)*

**Report Description**

This report generates a list of all active encounters with their associated dietary requirements. The report includes:
- Patient details and current location
- Dietary requirements and restrictions.

**Filters**

Facility, Area

**Default date range**: allTime


---

### Encounter prescription discharge summary *(sensitive version available)*

**Report Description**

This report shows the total quantity of medication selected for discharge for each of the selected drugs (all drugs when none are selected) within a specified date range, based on what clinicians recorded at discharge rather than pharmacy dispensing records. For deployments that record dispensing via the pharmacy dispensing module instead, use the 'Medication dispensed summary' report.

**Filters**

Facility, Drug

**Default date range**: 30days


---

### Encounter summary by end date *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had an encounter ended within the specified report parameters. Each row in the report represents an encounter, including details of the patient and their encounter. Patients are listed in order of the most recent encounter end date and time. Test patients are excluded. When filtering by encounter type, Outpatient and Emergency are decided by the type the encounter started as, and Inpatient includes any encounter that was admitted, so an emergency encounter that was admitted is counted under both Emergency and Inpatient.

The below information is included for each encounter:
- Encounter start and end dates and times with length of stay.
- Facility at which the encounter occurred.
- List of encounter types assigned during each encounter. Triage encounters include details of the triage category, arrival mode and wait time.
- Encountering and discharging clinicians.
- Discharge information including disposition, discharging department, area, and location with timestamps.
- Complete history of all assigned departments, areas, and locations with date and time assignments.
- Invoice finalised date and invoice product categories associated with the encounter.

All clinical data is listed chronologically within each cell. The below is a summary of the clinical information included for each encounter:
- List of diagnoses. Diagnoses with a status of Disproven or Recorded in error are excluded from the report.
- List of medications prescribed.
- List of vaccinations recorded.
- List of procedures performed.
- List of lab requests. Lab requests with a status of Cancelled, Deleted or Entered in error are excluded from the report.
- List of imaging requests. Imaging requests with a status of Cancelled, Deleted or Entered in error are excluded from the report.
- All clinical notes recorded throughout the encounter.
- Reason for encounter as documented.

**Filters**

Facility, Department, Area, Patient billing type, Supervising clinician, Encounter type

**Default date range**: 7days


---

### Encounter summary by start date *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had an encounter started within the specified report parameters, including encounters that have not yet been discharged. Each row in the report represents an encounter, including details of the patient and their encounter. Patients are listed in order of the most recent encounter start date and time. Test patients are excluded. When filtering by encounter type, Outpatient and Emergency are decided by the type the encounter started as, and Inpatient includes any encounter that was admitted, so an emergency encounter that was admitted is counted under both Emergency and Inpatient.

The below information is included for each encounter:
- Encounter start and end dates and times with length of stay.
- Facility at which the encounter occurred.
- List of encounter types assigned during each encounter. Triage encounters include details of the triage category, arrival mode and wait time.
- Encountering and discharging clinicians.
- Discharge information including disposition, discharging department, area, and location with timestamps.
- Complete history of all assigned departments, areas, and locations with date and time assignments.
- Invoice finalised date and invoice product categories associated with the encounter.

All clinical data is listed chronologically within each cell. The below is a summary of the clinical information included for each encounter:
- List of diagnoses. Diagnoses with a status of Disproven or Recorded in error are excluded from the report.
- List of medications prescribed.
- List of vaccinations recorded.
- List of procedures performed.
- List of lab requests. Lab requests with a status of Cancelled, Deleted or Entered in error are excluded from the report.
- List of imaging requests. Imaging requests with a status of Cancelled, Deleted or Entered in error are excluded from the report.
- All clinical notes recorded throughout the encounter.
- Reason for encounter as documented.

**Filters**

Facility, Department, Area, Patient billing type, Supervising clinician, Encounter type

**Default date range**: 7days


---

### Hospital admissions by area summary *(sensitive version available)*

**Report Description**

This report provides a statistical summary of hospital admissions by area for the selected parameters. Indicators are reported chronologically by month. E.g. if user selects range 10/01/23-20/02/23 the report should pull in all details for whole of January (Jan 1 to Jan 31) and partial details for Feb (Feb 1 to Feb 20). 

Details on how each indicator is calculated are provided below:
- Number of admissions = Number of hospital admissions for specified month by area. Where area is the last area the patient was located prior to discharge/at reporting. 
- Number of discharges = Number of patients discharged from a hospital admission for specified month by area. Where area is the last area the patient was located prior to discharge. 
- Number of deaths = Number of deceased patients that had an active hospital admission for specified month by area when their death was recorded. Where area is the last area the patient was located prior to death. 
- Number of transfers into area = Number of patients assigned to area during a hospital admission for the specified month. 
- Number of transfers out of area = Number of patients moved from area to another area during a hospital admission for the specified month.
- Average length of stay: LOS for single patient = Date of discharge - Date of admission. If these are the same dates, then LOS = 1. Therefore, ALOS = (Sum of LOS for patients discharged in specified month by area)/(Number of patients discharged in specified month by area). ALOS is reported to the accuracy of tenths, i.e. 0.1. Source - https://gateway.euro.who.int/en/indicators/hfa_540-6100-average-length-of-stay-all-hospitals/#:~:text=Total%20number%20of%20occupied%20hospital,is%20set%20to%20one%20day
- Number of patient days = Total number of days patients are assigned to the specified area. 
- Number of beds = Number of locations within an area (as per deployment configuration). This excludes locations that have a status of historical or no maximum occupancy (i.e. max occupancy does not equal 1). 
- Bed occupancy (%) = (Number of patient days in specified month by area / (Number of locations in area * Days in month)) * 100. Only locations with a max occupancy of 1 are included in number of locations in area count. If report is generated part way through a month, e.g. report generated on the 15th of March that includes March statistics, Days in month = 15. Note that it is possible for bed occupancy to be greater than 100% if a patient is admitted and discharge on the same day and another patient is admitted to the same bed on that same day. Bed occupancy (%) is reported to the accuracy of tenths, i.e. 0.1. Source - https://gateway.euro.who.int/en/indicators/hfa_542-6210-bed-occupancy-rate-acute-care-hospitals-only/.

**Filters**

Facility, Area

**Default date range**: 30days


---

### Hospital admissions by department summary *(sensitive version available)*

**Report Description**

This report provides a statistical summary of hospital admissions by department for the selected parameters. Indicators are reported chronologically by month. E.g. if user selects range 10/01/23 -20/02/23 the report should pull in all details for whole of January (Jan 1 to Jan 31) and partial details for Feb (Feb 1 to Feb 20). 

Details on how each indicator is calculated are provided below:
- Number of admissions = Number of hospital admissions for specified month by department. Where department is the last department the patient was assigned prior to discharge/at reporting. 
- Number of discharges = Number of patients discharged from a hospital admission for specified month by department. Where department is the last department the patient was assigned prior to discharge. 
- Number of deaths = Number of deceased patients that had an active hospital admission for specified month by department when their death was recorded. Where department is the last department the patient was assigned prior to death. 
- Number of transfers into department = Number of patients assigned to department during a hospital admission for the specified month. 
- Number of transfers out of department = Number of patients moved from department to another department during a hospital admission for the specified month.
- Average length of stay: LOS for single patient = Date of discharge - Date of admission. If these are the same dates, then LOS = 1. Therefore, ALOS = (Sum of LOS for patients discharged in specified month by department)/(Number of patients discharged in specified month by department). ALOS is reported to the accuracy of tenths, i.e. 0.1. Source - https://gateway.euro.who.int/en/indicators/hfa_540-6100-average-length-of-stay-all-hospitals/#:~:text=Total%20number%20of%20occupied%20hospital,is%20set%20to%20one%20day

**Filters**

Facility, Department

**Default date range**: 30days


---

### Hospital admissions by location summary *(sensitive version available)*

**Report Description**

This report provides a statistical summary of hospital admissions by location for the selected parameters. Statistics are reported chronologically by month. E.g. if user selects range 10/01/23 -20/02/23 the report should pull in all details for whole of January (Jan 1 to Jan 31) and partial details for Feb (Feb 1 to Feb 20). 

Details on how each indicator is calculated are provided below:
- Number of admissions = Number of hospital admissions for specified month by location. Where location is the last area the patient was located prior to discharge/at reporting. 
- Number of discharges = Number of patients discharged from a hospital admission for specified month by area. Where area is the last area the patient was located prior to discharge. 
- Number of deaths = Number of deceased patients that had an active hospital admission for specified month by area when their death was recorded. Where area is the last area the patient was located prior to death. 
- Number of transfers into area = Number of patients assigned to area during a hospital admission for the specified month. 
- Number of transfers out of area = Number of patients moved from area to another area during a hospital admission for the specified month.
- Average length of stay: LOS for single patient = Date of discharge - Date of admission. If these are the same dates, then LOS = 1. Therefore, ALOS = (Sum of LOS for patients discharged in specified month by area)/(Number of patients discharged in specified month by area). ALOS is reported to the accuracy of tenths, i.e. 0.1. Source - https://gateway.euro.who.int/en/indicators/hfa_540-6100-average-length-of-stay-all-hospitals/#:~:text=Total%20number%20of%20occupied%20hospital,is%20set%20to%20one%20day
- Number of patient days = Number of days of active hospital admissions for the specified month by area. Where day of patient admission = day 1. 
- Number of beds = Number of locations within an area (as per deployment configuration). This excludes locations that have a status of historical or no maximum occupancy (i.e. max occupancy does not equal 1). 
- Bed occupancy (%) = (Number of patient days in specified month by area / (Number of locations in area * Days in month)) * 100. Only locations with a max occupancy of 1 are included in number of locations in area count. If report is generated part way through a month, e.g. report generated on the 15th of March that includes March statistics, Days in month = 15. Note that it is possible for bed occupancy to be greater than 100% if a patient is admitted and discharge on the same day and another patient is admitted to the same bed on that same day. Bed occupancy (%) is reported to the accuracy of tenths, i.e. 0.1. Source - https://gateway.euro.who.int/en/indicators/hfa_542-6210-bed-occupancy-rate-acute-care-hospitals-only/.

**Filters**

Facility, Location

**Default date range**: 30days


---

### Imaging requests line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had an imaging request created and details of that imaging request for the selected parameters. Patients are listed in chronological order based on the lab request date and time. 

If an imaging request has more than one area to be imaged than the request will be reported across multiple lines. The report includes imaging requests with all statuses and if a request has been cancelled will display the reason for cancellation.  

**Filters**

Facility, Requesting clinician, Status, Imaging type

**Default date range**: 24hours


---

### Imaging requests summary *(sensitive version available)*

**Report Description**

This report generates a statistical summary of imaging requests by date, department and imaging type. Each indicator is reported by day. Dates are listed chronologically by department and imaging type. Imaging requests with a status of cancelled, deleted or entered in error are excluded from this report. 

Details on how each indicator is calculated are provided below:
- Total new requests = The number of imaging requests generated on the specified day. 
- Total requests not yet completed = The number of imaging requests made on or before the specified day that were not completed by the end of that day, including requests in progress. This number may include requests generated on a different date. 
- Total requests completed = The number of imaging requests with status updated to completed on the specified day. 

**Filters**

Facility, Department, Imaging type

**Default date range**: 30days


---

### Incomplete referrals *(sensitive version available)*

**Report Description**

This report lists all patients that have a pending referral for the selected parameters.

**Filters**

Facility, Village, Doctor/Nurse

**Default date range**: allTime


---

### Invoice products summary

**Report Description**

This report provides a summary of all invoice products, including their insurable status, category, pricing and charging type across all price lists, and insurance coverage across all insurance plans. When a facility is selected, only products available at that facility are listed, and price and charging values are shown only for the price lists that apply to that facility.

**Filters**

Facility

**Default date range**: allTime


---

### Lab requests line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had a lab request created and details of the request for the selected parameters. Patients are listed in chronological order based on the lab request date and time.  

The report includes lab requests for all statuses and if a request has been cancelled will display the reason for cancellation. 

**Filters**

Facility, Requesting clinician, Test category, Status

**Default date range**: 7days


---

### Lab requests summary

**Report Description**

This report provides a statistical summary of lab requests by date, department and lab test category.

**Filters**

Facility, Department, Category

**Default date range**: allTime


---

### Lab tests line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had a lab test created. Patients are listed in chronological order based on the lab request date and time.

**Filters**

Facility, Status, Test category

**Default date range**: 7days


---

### Location bookings line list *(sensitive version available)*

**Report Description**

This report generates a list of all location bookings for the selected parameters. Patients are listed in chronological order by date and time of booking

**Filters**

Facility, Area, Clinician, Booking type, Status

**Default date range**: next30days


---

### Medication administration record line list *(sensitive version available)*

**Report Description**

This report lists every prescription created in the selected date range for the selected medications (all medications when none are selected). For each prescription it shows the prescriber, dose and route and, from the medication administration record, its status (Given, Not given, or Not recorded for a scheduled dose with no status yet) and, for each dose given, when it was given and by whom. One line per dose given; an administration with no dose given, or a prescription with no administration record, still appears once with those columns blank. Administration records marked as entered in error are excluded. The date range applies to the prescription date. Department and location are where the patient was when the dose was given (or, with no dose, when it was due or prescribed).

**Filters**

Facility, Medication, Department, Location

**Default date range**: 7days


---

### Medication dispensed summary *(sensitive version available)*

**Report Description**

This report shows quantity of medication dispensed for each of the selected drugs (all drugs when none are selected) within a specified date range, based on dispense records.

**Filters**

Facility, Drug

**Default date range**: 30days


---

### Ongoing conditions line list

**Report Description**

This report lists all patients with ongoing conditions for the selected parameters.

**Default date range**: 7days


---

### Outpatient appointments line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients with a scheduled appointment for the selected parameters. Patients are listed in chronological order by date and time of scheduled appointment

**Filters**

Facility, Area, Clinician, Appointment type, Status

**Default date range**: next30days


---

### Patient emergency encounters summary *(sensitive version available)*

**Report Description**

This report generates a summary showing the number of triage (emergency room encounter) records per patient within a specified date range. The report defaults to the past 30 days and can be filtered by patient display ID. Patients are listed alphabetically by last name.

**Filters**

Facility, Patient (or leave blank for all patients)

**Default date range**: 30days


---

### Prescription line list *(sensitive version available)*

**Report Description**

This report generates a list of all prescription created in the selected date range. Prescriptions are listed in order of most recent prescribed date and time.

**Filters**

Facility

**Default date range**: 7days


---

### Procedures line list *(sensitive version available)*

**Report Description**

This report pulls list of all patients that have documented procedures during the selected date period 

**Filters**

Facility, Procedure clinician, Department, Area, Location

**Default date range**: 24hours


---

### Program registry line list

**Report Description**

This report generates the same data that appears on the Registry page. This report will include all people registered within the date range selected in order of the newest (most recent) registration to the oldest. Any patients removed from the register should not be included in this report (see another report called Program Registry Removed Patients).
Home village: Per patient details
Currently in: Can be village or facility, depends how the register is confugured. Will only be completed if a form associated with the register includes this field.
Related conditions: Lists all related conditions associated with the patient and the register they are on (conditions listed at the time of report generation, any conditions removed previously are not included)
Status: Current status of the patient per the 'status' function within the register.
Date of registration: Date the patient was added to this registry. If patient has been added to this registry more than once (i.e. added, removed, added again), the date listed is the date of the current addition to the register.
Registered by: Name of Tamanu user who added the patient to this registry
Registering facility: Facility selected when patient is first added to the registry

**Filters**

Facility, Registry, Subdivision, Division

**Default date range**: allTime


---

### Program registry removed patients line list

**Report Description**

This report generates a list of all patients who have been removed from the registry. This report will include all people removed via workflow 'patient active -> remove' (i.e. does not include patients who were deleted from the registry using workflow 'patient active -> delete') within the date range selected in order of the newest removal to the oldest. Those still active on the register are not included in this report.
Home village: Per patient details
Registering facility: Facility selected when patient is first added to the registry
Related conditions: Lists all related conditions associated with the patient and the register they are on (conditions listed at the time of removal)
Status: Last status of the patient per the 'status' function within the register at the time of removal from the register.
Registered by: Name of user who added the patient to the registry
Date of registration: Date the patient was added to this registry. If patient has been added to this registry more than once (i.e. added, removed, added again), the date listed is the first addition to the register.
Date of removal: Date the patient was removed from the registry (if patient is added to a registry, removed, later added again and removed again, the report will list the most recent removal)
Removed by: Name of user who removed the patient from the registry

**Filters**

Facility, Registry

**Default date range**: allTime


---

### Recent diagnoses line list *(sensitive version available)*

**Report Description**

This report lists all patients that have had any of the selected diagnoses recorded (all diagnoses when none are selected). Diagnoses with a certainty of 'Confirmed', 'Suspected', or 'Emergency' are included. Diagnoses with a certainty of 'Disproven' or 'Recorded in error' are excluded.

**Filters**

Facility, Village, Diagnosis, Clinician

**Default date range**: 24hours


---

### Registered births line list

**Report Description**

This report generates a list of all registered births for the selected parameters. Patients are listed in chronological order by date and time of birth. The report also includes key demographic information and birth details for each patient.

**Filters**

Facility, Village

**Default date range**: 7days


---

### Registered patients by dob line list

**Report Description**

This report generates a list of all patients that have been registered, including date of registration and which user completed the registration. Patients are listed in chronological order by date of administration. The report also includes key demographic information for each patient. 

**Default date range**: 7days


---

### Registered patients daily summary

**Report Description**

This report generates a summary of the number of patients that have been registered by date and sex for the selected date range. 

**Default date range**: allTime


---

### Registered patients line list

**Report Description**

This report generates a list of all patients that have been registered, including date of registration and which user completed the registration. Patients are listed in chronological order by date of administration. The report also includes key demographic information for each patient. 

**Default date range**: 7days


---

### Task followup register *(sensitive version available)*

**Report Description**

This report lists tasks assigned to a designation, so the staff holding that designation can review what was done and follow up what was not. Each row is one task. Leave 'Designation' blank to see every designation's tasks, or set it to (for example) Physiotherapist for that designation's register alone.
Tamanu places no encounter-type restriction on tasks, so a task raised during an emergency, clinic or triage encounter is included alongside inpatient admissions. Use 'Encounter type' to narrow the register -- select 'Hospital admission' on its own for an inpatient-only view. Leaving it blank returns every type, so a missed task is never hidden by the encounter it was raised under.
Tasks are selected by when they fell due, so a task that came due within the date range appears whether or not the encounter started in it.
Task status maps Tamanu's three stored statuses onto four outcomes: 'Completed'; 'Outstanding' for a task still to do; 'Missed' for a repeating task the system marked not completed because it went more than two days past due; and 'Not completed' for a task a clinician marked not completed, with their reason shown alongside.
Only tasks assigned to at least one designation are included -- an unassigned task belongs to nobody to follow up. Medication due tasks are excluded, as they exist only to drive the ward dashboard. Deleted tasks are excluded.
'Length of stay' is the span between the encounter starting and ending, so it reads as a length of stay for an admission and as the encounter's duration for a shorter encounter type.
'Notes recorded by designation' is Yes when someone currently holding one of the task's designations authored a note on that encounter, or a note was recorded on their behalf. It reflects designations as they stand now, not as they stood when the note was written.

**Filters**

Designation, Encounter type, Facility, Area, Patient, Task status

**Default date range**: 30days


---

### Upcoming vaccinations line list

**Report Description**

This report generates upcoming vaccination schedules for patients up to 18 years old by default or for patients born within the user-selected date range. Set the 'Exclude overseas patients' filter to Yes to drop patients whose recorded country of residence is set to an overseas country.

**Filters**

Category, Vaccine, Vaccine status, Village, Exclude overseas patients (default No)

**Default date range**: 18years


---

### Usage quality metrics patient details

**Report Description**

This report generates usage quality metrics on patient details. The report provides a summary on the total patients in the database, total with incomplete name, missing date of birth, invalid date of birth, missing location entry, missing contact entry and patients that have been merged.

**Default date range**: allTime


---

### Usage quality metrics patient registrations

**Report Description**

This report generates usage quality metrics on patient registrations. The report provides a summary by selected date range on the total new patient registrations, total birth registrations, and total incorrect registrations (patient instead of birth) for under 6 months old.

**Default date range**: 30days


---

### User access audit report

**Report Description**

This report generates a comprehensive list of all active users in the system for auditing purposes. The report includes user identification, contact information, roles, designations, and associated permissions.

The following details are included for each user:
- User name: The display name of the user
- User ID: The unique identifier for the user
- Email address: The user's email address
- Role: The role assigned to the user
- Designations: All designations assigned to the user (comma-separated if multiple)
- Role permissions: All permissions associated with the user's role, displayed in verb:noun format (e.g., read:Patient, write:Encounter)

This report is designed to support government auditing requirements by providing a complete overview of user access levels and permissions.

**Filters**

Role

**Default date range**: allTime


---

### User audit line list *(sensitive version available)*

**Report Description**

This report generates a summary of user activity for all current and discharged inpatient, emergency and outpatient encounters for the selected date range. Encounters are listed in chronological order by encounter start date and time. 

The following details are included for each encounter:
- User name: The user assigned as the supervising clinician at the time of report generation or at time of discharge  
- Role: The role of the supervising clinician 
- Patient category: Patient billing type
- Triage category: Triage category for the patient if an emergency encounter
- Department: Assigned department at the time of report generation or at time of discharge  
- Area: Assigned area at the time of report generation or at time of discharge  
- Location: Assigned location at the time of report generation or at time of discharge
- Notes start time: The time first note was completed (excludes system generated notes)
- Notes end time: The time the final note was completed (excludes system generated notes)
- Discharges: Specifies whether or not the patient has been discharged
- Non-discharge by clinicians: If patient is automatically discharged, this column will display the name of the clinician who last authored a note or who the note was written on behalf of

**Filters**

Facility, Department, Area

**Default date range**: 24hours


---

### User login activity

**Report Description**

This report lists every activated user (excluding the system user) with their role, designation, allowed facilities, the date of their last login and the number of times they logged in during the selected date range.

Users who have never logged in are included with a blank last log in date. Use it to identify users who are not actively using Tamanu.

This report reads login records held on the central server, so it is available for all facilities only. Logins made through a facility server are recorded centrally and are not copied back to the facility.

**Filters**

Facility, Role, Designation

**Default date range**: 30days


---

### Vaccine audit line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have a vaccination record deleted or updated from 'Not given' to 'Given'. Patients are listed alphabetically by last name and date of vaccination in chronological order. There is one row for each change of status, and the date range is the date of the vaccination. Every change of a vaccination in the range is listed, whenever the change was made. 

The report includes the following information in addition to the vaccination date and name:
Vaccination status: Where 'Recorded in error' is the status of a deleted record and 'Historical' is the status of a vaccine recorded as 'Not given' that is now recorded as 'Given'
Vaccine recorded by: The username associated with the person logged into Tamanu at the time the vaccine record was originally created
Given by: The healthcare worker that was recorded as administering the now deleted vaccination record 
Change number: The position of the change among the status changes of that vaccination record
Record modified by: The user who made the change, from Tamanu's change history
Record modification date: When the change was made
Previous status: The status the record had before the change. Blank for the first entry in the record's change history
Status after change: The status the record had after the change
 

**Filters**

Facility, Village, Category, Vaccine, Status

**Default date range**: 7days


---

### Vaccine line list *(sensitive version available)*

**Report Description**

This report generates a list of all patients that have had a vaccination recorded for the selected parameters. Patients are listed alphabetically by last name and date of vaccination in chronological order. 

The report includes vaccinations with statuses of both 'Given' and 'Not given', and each vaccination recorded is listed on a single row. If a vaccination was initially recorded as 'Not given' and is later marked as 'Given', only the vaccination record with a status of 'Given' will be included in the report.

**Filters**

Facility, Village, Category, Vaccine

**Default date range**: 7days


---

