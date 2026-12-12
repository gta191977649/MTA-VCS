local weekdays={"MON","TUE","WED","THU","FRI","SAT","SUN"}

function CalendarFields(date)
    local weekday=(date.weekday+6)%7+1
    return {year=date.year+1900,month=date.month+1,day=date.monthday,hour=date.hour,
        minute=date.minute,second=date.second,weekday=weekday,weekdayName=weekdays[weekday]}
end
